# Copyright (c) 2026-2027 Andrew Youll. MIT licence (see LICENSE).
import struct,sys
d=open(sys.argv[1] if len(sys.argv)>1 else 'rom.img','rb').read(); w=lambda o: struct.unpack_from('<I',d,o)[0]
# the module chain: each has its size in the word before; find UtilityModule's title
i=d.find(b'UtilityModule\0'); best=None
def title(m):
    t=w(m+16)
    if not 0<t<0x200000 or m+t>=len(d): return None
    e=d.find(b'\0',m+t,m+t+40); s=d[m+t:e] if e>0 else b''
    return s.decode() if s and all(32<c<127 for c in s) else None
for m in range(i-0x20000&~3,i,4):
    if m>0 and m+w(m+16)==i: best=m;break
m=best; n=0
size=w(m-4); m+=size   # UtilityModule's own size word covers the kernel's rest?
def chain(m):
    global n
    out=[]
    while m<len(d):
        s=w(m-4)
        if s==0 or s>0x200000: break
        out.append((m,s,title(m))); m+=s
    return out
if __name__=='__main__':
    print(hex(best),hex(w(best-4)))
    for a in range(best,best+0x40000,4):
        c=chain(a)
        if len(c)>60 and all(x[2] for x in c[:10]): break
    for k,(a,s,t) in enumerate(c): print(k,hex(a),s,t,end=' | ')
