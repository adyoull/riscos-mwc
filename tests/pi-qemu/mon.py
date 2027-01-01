# Copyright (c) 2026-2027 Andrew Youll. MIT licence (see LICENSE).
import socket,json,sys,time
s=socket.socket(socket.AF_UNIX); s.connect(sys.argv[1]); f=s.makefile('rw')
f.readline()
def q(c,**a):
    f.write(json.dumps({'execute':c,'arguments':a})+'\n'); f.flush()
    while 1:
        r=json.loads(f.readline())
        if 'return' in r or 'error' in r: return r.get('return',r)
q('qmp_capabilities')
for c in sys.argv[2:]:
    if c.startswith('shot:'): print(q('screendump',filename=c[5:]))
    elif c.startswith('sleep:'): time.sleep(float(c[6:]))
    else: print(q('human-monitor-command',**{'command-line':c}))
