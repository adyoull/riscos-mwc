# Copyright (c) 2026-2027 Andrew Youll. MIT licence (see LICENSE).
import struct,sys
fs=[]
for a in sys.argv[2:]:
    n,t,p=a.split('=') if a.count('=')==2 else None
    fs.append((n,int(t,16),open(p,'rb').read()))
off=4096; h=b''; body=b''
for n,t,x in fs:
    x+=(b'\n' if t in (0xfff,0xfeb,0xfd1) else b'\0')*(-len(x)%4); h+=('RAM::RamDisc0.$.'+n).encode().ljust(32,b'\0')+struct.pack('<III',t,off+len(body),len(x)); body+=x
open(sys.argv[1],'wb').write(h.ljust(4096,b'\0')+body)
