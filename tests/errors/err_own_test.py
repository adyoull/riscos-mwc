# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
# After build.sh, from the top of the repository: python3 tests/errors/err_own_test.py (needs unicorn)
# err_own of the real builds, in an emulator
import subprocess,struct,random,re,sys
from unicorn import *; from unicorn.arm_const import *
eq={}
sys.path.insert(0, 'tests'); from source import lines       # (the whole source, mwc.s and src/)
for l in lines():
    m=re.match(r'\s+\.equ\s+(\w+),\s*(\d+)\s*(@|$)',l)
    if m: eq.setdefault(m[1],int(m[2]))
def go(elf,binf,cpu):
    y={l.split()[2]:int(l.split()[0],16) for l in subprocess.check_output(['arm-none-eabi-nm',elf],text=True).splitlines() if len(l.split())==3}
    u=Uc(UC_ARCH_ARM,UC_MODE_ARM); u.ctl_set_cpu_model(cpu)
    # MMU on, so ATS works: sections from a table at &4000000; module at 0, thread &30000000, errors &31000000 (2 small pages mapped, then not), app &100000
    TT=0x4000000; u.mem_map(TT,0x100000); u.mem_map(0,0x100000)
    P=0x5000000; u.mem_map(P,0x300000)
    t=bytearray(16384); 
    def sec(va,pa): t[(va>>20)*4:(va>>20)*4+4]=struct.pack('<I',(pa&~0xFFFFF)|0xC02)
    sec(0,0); sec(TT,TT); sec(0x30000000,P); sec(0x100000,P+0x200000)
    l2=TT+0x8000; t[(0x31000000>>20)*4:(0x31000000>>20)*4+4]=struct.pack('<I',l2|1)
    u.mem_write(TT,bytes(t)); 
    for i in range(2): u.mem_write(l2+4*i,struct.pack('<I',P+0x100000+i*4096|0x32))
    u.mem_write(0,open(binf,'rb').read()); 
    s=TT+0xC000   # turn the MMU on
    c=[0xEE020F10,0xE3E01000,0xEE031F10,0xEE112F10,0xE3822001,0xEE012F10,0xF57FF06F]
    u.mem_write(s,b''.join(struct.pack('<I',x) for x in c)); u.reg_write(UC_ARM_REG_CPSR,0x1D3); u.reg_write(UC_ARM_REG_R0,TT); u.emu_start(s,s+4*len(c))
    T=0x30000100; CTX=T+eq['T_CTX']; EB=T+eq['T_EBUF']; EN=T+eq['T_ENEXT']; pT=P+0x100
    W=lambda va,b:u.mem_write({3:P,}[va>>28] + (va&0xFFFFF) if va>>20==0x300 else P+0x100000+(va&0x1FFF) if va>>20==0x310 else P+0x200000+(va&0xFFFFF),b)
    R=lambda va,n:bytes(u.mem_read(P+(va&0xFFFFF),n))
    random.seed(3); nxt=0; n=[0]*4
    for i in range(6000):
        r=[random.getrandbits(32) for _ in range(10)]; W(CTX,struct.pack('<10I',*r))
        num=random.choice([0,35,0x20E23,random.getrandbits(32)]); L=random.choice([0,1,5,40,200,249,250,251,252,253,300]); txt=bytes(random.randint(1,255) for _ in range(L))+b'\0'
        k=random.random(); at=None
        if k<.6: at=0x31000000+random.randint(0,0x2000-4-len(txt)); exp='copy'
        elif k<.75: at=0x31000000+0x1000-random.randint(0,200); exp='copy'
        elif k<.8: at=0x31002000-random.randint(5,30); exp='cut'
        elif k<.83: at=0x31002000-random.randint(1,3); exp='same'
        elif k<.86: at=random.choice([0x31002000,0x40000000,0xFFFFFFF0]); exp='same'
        elif k<.91: at=0x100000+random.randint(0,4000); exp='same'
        elif k<.96: at=0x31000000+random.randint(0,4000); r[random.randint(0,9)]=at; W(CTX,struct.pack('<10I',*r)); exp='same'
        else: at=EB+random.randint(0,1023); exp='same'
        d=struct.pack('<I',num)+txt
        if at>>20==0x310: 
            for j,b in enumerate(d):
                if at+j<0x31002000: W(at+j,bytes([b]))
        if exp=='cut': d=d[:0x31002000-at]; 
        before=R(T,1700)
        g=[random.getrandbits(32) for _ in range(13)]; g[0]=at; g[10]=CTX
        f=0x13|random.getrandbits(4)<<28|(random.random()<.5)<<7
        u.reg_write(UC_ARM_REG_CPSR,f)
        for j in range(13): u.reg_write(UC_ARM_REG_R0+j,g[j])
        u.reg_write(UC_ARM_REG_SP,0x300F0000); u.reg_write(UC_ARM_REG_LR,0xF0000)
        u.emu_start(y['err_own'],0xF0000,count=6000)
        assert u.reg_read(UC_ARM_REG_PC)==0xF0000 and u.reg_read(UC_ARM_REG_SP)==0x300F0000
        assert [u.reg_read(UC_ARM_REG_R0+j) for j in range(1,11)]==g[1:11],i
        assert u.reg_read(UC_ARM_REG_CPSR)==f
        z=u.reg_read(UC_ARM_REG_R0); a=R(T,1700)
        if exp=='same': assert z==at and (a==before or at in (0x31001ffd,0x31001ffe,0x31001fff)),(i,hex(at)); n[0]+=1
        else:
            assert z==EB+nxt*256,(i,hex(z)); body=d[4:]; body=body[:body.index(0)] if 0 in body else body
            want=d[:4]+body[:251]+b'\0'
            o=z-T; assert a[o:o+len(want)]==want,(i,L,exp); nxt=(nxt+1)&3
            chk=bytearray(before); chk[o:o+256]=a[o:o+256]; chk[552:556]=struct.pack('<I',nxt); assert bytes(chk)==a; n[1]+=1
    print(elf.split('/')[-1],'PASS: left alone',n[0],'copied',n[1])
go('build/a9.elf','dist/MWC-A9,ffa',UC_CPU_ARM_CORTEX_A9); go('build/pi.elf','dist/MWC,ffa',UC_CPU_ARM_CORTEX_A15)
