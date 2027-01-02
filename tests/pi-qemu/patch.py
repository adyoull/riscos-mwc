# Copyright (c) 2026-2027 Andrew Youll. MIT licence (see LICENSE).
import struct
d=bytearray(open('rom.img','rb').read()); w=lambda o: struct.unpack_from('<I',d,o)[0]
def p(o,v): struct.pack_into('<I',d,o,v)
p(0x40cc,0xe1a00000)
# free space at the HAL's end
e=0x10000
while w(e-4) in (0,0xffffffff): e-=4
free=e+16; print('free from',hex(free),'to 0x10000')
n=0
b=lambda a,t: 0xea000000|((t-a-8)>>2&0xffffff)
def detour(o):
    global free
    v=w(o); rd=v>>12&15; p(free,v&~0x00400000); p(free+4,0xe20000ff|rd<<16|rd<<12); p(free+8,b(free+8,o+4)); p(o,b(o,free)); free+=12
for o,x in ((0x5228,0xe5d10000),(0x5314,0xe5dc200c),(0x5364,0xe5dc200c)):
    assert w(o)==x; detour(o)
open('q1.img','wb').write(d)
import mods
c={t:(a,s) for a,s,t in mods.chain(0x20f54)}
for t in ('DWCDriver','XHCIDriver','VCHIQ','BCMSound','SDIODriver','EtherGENET','BootNet'):
    a,s=c[t]
    for k in (1,2,3,7,8): p(a+4*k,0)      # no init, final, service or SWIs
a,s=c['Desktop']; m=open('desk.bin','rb').read(); assert len(m)<=s-4
d[a:a+len(m)]=m
open('q1.img','wb').write(d)
