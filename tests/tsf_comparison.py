"""Same service, desktop and workload before and after controlled EOF churn."""
import ctypes
import json
import os
from pathlib import Path
import platform
import subprocess
import sys
import time

import psutil
import pipe_soak as probe
from pipe_soak import Pipe, sample, require, ECHO, END

require(os.getenv("RUNNER_ENVIRONMENT") == "github-hosted" and
        os.getenv("GITHUB_ACTIONS") == "true" and os.getenv("RUNNER_OS") == "Windows",
        "disposable Windows only")
probe.kernel = ctypes.windll.kernel32
probe.kernel.CreateFileW.restype = ctypes.c_void_p
legacy = "--baseline" in sys.argv
server, = [p for p in psutil.process_iter(["name"]) if p.info["name"] == "CreeIMEServer.exe"]
started = time.monotonic()


def checkpoint(label, pipe, sid, stale):
    require(server.is_running(), "unexpected server restart")
    stats = sample(pipe, sid, 100)
    row = dict(stage=label, model="clean-default", environment=platform.platform(),
               build=os.environ["TEST_BUILD"], test_commit=os.environ["GITHUB_SHA"],
               elapsed_s=round(time.monotonic()-started, 3), stale=stale, **stats,
               private=server.memory_info().private, handles=server.num_handles(),
               threads=server.num_threads())
    if not legacy:
        row["native"] = probe.counters(server)
    print(json.dumps(row), flush=True)
    with Path("comparison.jsonl").open("a", encoding="utf8") as output:
        print(json.dumps(row), file=output)
    for mode in ("--cree", "--pinyin"):
        if not legacy:
            before = probe.counters(server)["choices"]
        result = subprocess.run([str(Path("tsf_host.exe").resolve()), mode], capture_output=True,
                                timeout=180, text=True, errors="replace")
        print(label, mode, result.returncode, result.stdout, flush=True)
        with Path("host.txt").open("a", encoding="utf8") as output:
            print(label, mode, result.returncode, result.stdout, file=output)
        require(result.returncode == 0, "TSF host failed")
        if not legacy:
            after = probe.counters(server)["choices"]
            delta = [b-a for a, b in zip(before, after)]
            print("Confirmed candidate positions", mode, delta, flush=True)
            require(delta == ([40, 0, 0, 0, 0] if mode == "--cree" else [0]*5),
                    "selection report count or cross-IME isolation")
    require(server.is_running() and pipe.request(ECHO, sid) == sid, "survivor lost")


with Pipe() as survivor:
    active = survivor.start()
    sample(survivor, active, 10)
    checkpoint("warm", survivor, active, 0)
    for _ in range(32):
        with Pipe() as client:
            client.request(END, client.start())
    checkpoint("normal-end-32", survivor, active, 0)
    abandoned = set()
    for _ in range(32):
        with Pipe() as client:
            abandoned.add(client.start())
    time.sleep(1)
    stale = {n for n in abandoned if survivor.request(ECHO, n) == n}
    checkpoint("abrupt-close-32", survivor, active, len(stale))
    if legacy:
        # A V0.34-only control, on a disposable account. Drop exactly the
        # synthetic orphan IDs we created, with no service or host reboot.
        for n in stale:
            survivor.request(END, n)
        require(all(survivor.request(ECHO, n) == 0 for n in stale), "recovery failed")
        checkpoint("explicit-reclaim", survivor, active, 0)
    else:
        require(not stale, "orphan remained")
    survivor.request(END, active)
