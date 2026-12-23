"""Isolated fixed-input replay for English re-entry and spacing."""
import ctypes, os, pipe_soak as t
t.require(os.getenv('RUNNER_ENVIRONMENT')=='github-hosted' and os.getenv('RUNNER_OS')=='Windows','disposable Windows')
t.kernel=ctypes.windll.kernel32
t.kernel.CreateFileW.restype=ctypes.c_void_p
with t.Pipe() as p:
    sid=p.start()
    def key(k):
        p.request(4,sid,k)
    def shift(right=False):
        k=0xffe2 if right else 0xffe1
        key(k)
        key(k|0x40000000)
    def report(title):
        lines=[r for r in p.body.split('\n') if r.startswith(('status.ascii_mode=','status.schema_id=','ctx.cand=','commit='))]
        print(title,ascii([s[:230] for s in lines]),flush=True)
    def enter(s,clear=True):
        for k in s.encode():key(k)
        report(s)
        if clear:p.request(12,sid)
    shift()
    enter('hell')
    shift()
    enter('nihao')
    shift(True)
    enter('hell',False)
    key(32)
    report('after-English-space')
    shift()
    shift(True)
    enter('nihao',False)
    key(32)
    report('after-Chinese-space')
    shift(True)
    enter('nihao',False)
    key(0xff1b)
    shift()
    enter('nihao')
    for i in range(3):
        shift()
        report('toggle')
        enter('hell')
        shift()
        enter('nihao')
    p.request(3,sid)
