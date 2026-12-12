"""Installed-service test. Only disposable hosted Windows, synthetic input only."""
import ctypes as c
import json
import math
import os
import platform
import struct
import sys
import time
from pathlib import Path


def require(ok, message):
    if not ok:
        raise RuntimeError(message)


def distribution(values):
    ordered = sorted(values)
    return dict(n=len(values), **{
        "p%d" % p: ordered[math.ceil(len(values)*p/100)-1] for p in (50, 95, 99)
    }, max=max(values), **{
        "gt%dms" % ms: sum(t > ms*1000 for t in values) for ms in (50, 100, 200)
    })


HELLO = "action=session\nsession.client_app=cree-perf.exe\nsession.client_type=tsf\n.\n"
ECHO, START, END, KEY = range(1, 5)


class Pipe:
    def __init__(self):
        name = r"\\.\pipe\%s\CreeIMENamedPipe" % os.environ["USERNAME"]
        for _ in range(100):
            h = kernel.CreateFileW(name, 0xc0000000, 0, None, 3, 0, None)
            if h != c.c_void_p(-1).value:
                self.h = c.c_void_p(h)
                break
            time.sleep(.01)
        else:
            raise c.WinError()
        if not kernel.SetNamedPipeHandleState(self.h, c.byref(c.c_ulong(2)), None, None):
            kernel.CloseHandle(self.h)
            raise c.WinError()
        self.buf = c.create_string_buffer(65540)

    def __enter__(self):
        return self

    def __exit__(self, *_):
        kernel.CloseHandle(self.h)

    def send(self, cmd, sid=0, arg=0, body=""):
        packet = struct.pack("<III", 0x8000+cmd, arg, sid)
        if body:
            packet += (body+"\0").encode("utf-16-le")
        size = c.c_ulong()
        if not kernel.WriteFile(self.h, packet, len(packet), c.byref(size), None):
            raise c.WinError()
        require(size.value == len(packet), "short write")

    def request(self, *args, **kwargs):
        self.send(*args, **kwargs)
        size = c.c_ulong()
        if not kernel.ReadFile(self.h, self.buf, len(self.buf), c.byref(size), None):
            raise c.WinError()
        require(size.value >= 4 and not size.value % 2, "bad reply")
        self.body = self.buf[4:size.value].decode("utf-16-le").split("\0")[0]
        return struct.unpack_from("<I", self.buf)[0]

    def start(self):
        sid = self.request(START, body=HELLO)
        require(sid and self.request(ECHO, sid) == sid, "session not live")
        return sid


def sample(p, sid, loops):
    require(p.request(ECHO, sid) == sid, "survivor lost")
    p.request(6, sid)
    keys, shift = [], []
    for _ in range(loops):
        for k in (110, 105, 0xff08, 0xff1b):
            start = time.perf_counter_ns()
            p.request(KEY, sid, k)
            keys.append((time.perf_counter_ns()-start)//1000)
            require("status." in p.body, "missing key response")
        for _ in range(2):
            start = time.perf_counter_ns()
            p.request(KEY, sid, 0xffe1)
            p.request(KEY, sid, 0x4000ffe1)
            shift.append((time.perf_counter_ns()-start)//1000)
    return dict(key_us=distribution(keys), shift_pair_us=distribution(shift))


def run(baseline):
    import psutil
    proc, = [p for p in psutil.process_iter(["name"]) if p.info["name"] == "CreeIMEServer.exe"]
    started = time.monotonic()
    info = dict(system=platform.platform(), model="clean-default", host="synthetic IPC",
                sha="c2f01fcc15a5539a45839630a59a0191d03c0267" if baseline else os.environ["GITHUB_SHA"])
    with Pipe() as live:
        sid = live.start()
        sample(live, sid, 10)
        n = 8 if "--quick" in sys.argv else 250
        for mode, count in [("warm", 0), ("end", n*4)] + [("eof", n)]*4:
            ids = set()
            for i in range(count):
                with Pipe() as client:
                    other = client.start()
                    ids.add(other)
                    if mode == "end":
                        client.request(END, other)
                        require(client.request(ECHO, other) == 0, "explicit END failed")
                if i % 10 == 0:
                    require(live.request(ECHO, sid) == sid, "live connection affected")
            time.sleep(1)
            still_live = sum(live.request(ECHO, n) == n for n in ids)
            report = dict(**info, mode=mode, count=count, distinct=len(ids), stale=still_live,
                          **sample(live, sid, 100), handles=proc.num_handles(),
                          threads=proc.num_threads(), private=proc.memory_info().private,
                          elapsed=round(time.monotonic()-started, 3))
            print(json.dumps(report), flush=True)
            with Path("soak.jsonl").open("a", encoding="utf8") as output:
                print(json.dumps(report), file=output)
            require(baseline or not still_live, "orphaned session")
        live.request(END, sid)


if __name__ == "__main__":
    require(os.environ.get("GITHUB_ACTIONS") == "true" and
            os.environ.get("RUNNER_ENVIRONMENT") == "github-hosted" and
            os.environ.get("RUNNER_OS") == "Windows", "disposable Windows runner required")
    kernel = c.windll.kernel32
    kernel.CreateFileW.restype = c.c_void_p
    run("--baseline" in sys.argv)
