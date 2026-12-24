"""Extra V0.37 aggregate tests. Only a disposable GitHub runner."""
import ctypes
import os
import psutil
import pipe_soak as t
from pipe_soak import require
require(os.getenv("GITHUB_ACTIONS")=="true" and os.getenv("RUNNER_ENVIRONMENT")=="github-hosted"
        and os.getenv("RUNNER_OS")=="Windows","disposable account only")
t.kernel = ctypes.windll.kernel32
t.kernel.CreateFileW.restype = ctypes.c_void_p
server, = [p for p in psutil.process_iter(["name"]) if p.info["name"] == "CreeIMEServer.exe"]
def stats(): return t.counters(server)["choices"]
def delta(start): return [b-a for a,b in zip(start,stats())]
def press(sid,code):
    p.request(t.KEY,sid,code)
    commit = any(line.startswith("commit=") for line in p.body.splitlines())
    p.request(t.KEY,sid,code|0x40000000)
    return commit
with t.Pipe() as p:
    sid=p.start()
    first=stats()
    def type_code():
        for k in b"tijiao": require(not press(sid,k),"unexpected early commit")
    type_code()
    press(sid,0xff1b)
    require(delta(first)==[0]*5,"Escape or browsing counted")
    type_code()
    require(press(sid,ord("2")),"numeric selection missing")
    print("Numeric choice",delta(first),flush=True)
    require(delta(first)==[0,1,0,0,0],"wrong numeric position")
    type_code()
    p.request(14,sid,2)
    require(press(sid,0xff60),"mouse selection did not arrive")
    print("Including mouse choice",delta(first),flush=True)
    require(delta(first)==[0,1,1,0,0],"wrong mouse position")
    p.request(t.END,sid)
    prev=stats()
    sid=p.request(t.START,body=t.HELLO.replace("type=tsf","type=ime"))
    type_code()
    require(press(sid,32),"non-TSF control")
    require(delta(prev)==[0]*5,"non-TSF choice counted")
    p.request(t.END,sid)
    print("PASS cancelled, numeric, mouse and non-TSF control",flush=True)
