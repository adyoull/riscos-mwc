# Runs MWC's lost-page-move routines (1.27) from the built image in Unicorn:
#   python3 lost_test.py build/pi.elf dist/MWC,ffa   (or a9.elf MWC-A9,ffa), after build.sh
# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
import sys,struct,subprocess,re
from unicorn import *; from unicorn.arm_const import *
elf=sys.argv[1]; binf=sys.argv[2]
syms={l.split()[2]:int(l.split()[0],16) for l in subprocess.check_output(['arm-none-eabi-nm',elf],text=True).splitlines() if len(l.split())==3}
def eq(n):return syms[n]
M=0x100000; MW=0x400000; SC=0x410000; ST=0x500000; L2=0x600000; SENT=0x700000
fails=0
def ck(n,c):
    global fails
    print(('ok   ' if c else 'FAIL ')+n); fails+=not c
class T:
    def __init__(s):
        u=s.u=Uc(UC_ARCH_ARM,UC_MODE_ARM); u.ctl_set_cpu_model(UC_CPU_ARM_CORTEX_A15 if hasattr(sys.modules[__name__],'UC_CPU_ARM_CORTEX_A15') else 15) if 0 else None
        u.mem_map(0,0x800000); u.mem_write(M,open(binf,'rb').read())
        s.w(MW+eq('MW_SC'),SC); s.swis=[]; u.hook_add(UC_HOOK_INTR,lambda u,n,x:s.intr(u,n,x)); s.setcpsr(0xD3)
        s.w(MW+eq('MW_L2PT'),L2)
    def setcpsr(s,v): s.u.reg_write(UC_ARM_REG_CPSR,v)
    def intr(s,u,no,_):
        pc=u.reg_read(UC_ARM_REG_PC); n=s.r(pc-4)&0xffffff; s.swis.append(n)
        u.reg_write(UC_ARM_REG_CPSR,(u.reg_read(UC_ARM_REG_CPSR)&~0x10000000))
    def w(s,a,v): s.u.mem_write(a,struct.pack('<I',v&0xffffffff))
    def r(s,a): return struct.unpack('<I',s.u.mem_read(a,4))[0]
    def e(s,n): return s.r(MW+eq('MW_EXT')+eq(n))
    def se(s,n,v): s.w(MW+eq('MW_EXT')+eq(n),v)
    def m(s,n): return s.r(MW+eq(n))
    def call(s,f,sp=ST,**k):
        u=s.u
        regs={i:0x1000+i for i in range(13)}; regs[11]=MW; regs[12]=MW
        for a,b in k.items(): regs[int(a[1:])]=b
        for i,v in regs.items(): u.reg_write(UC_ARM_REG_R0+i if i<13 else 0,v)
        u.reg_write(UC_ARM_REG_SP,sp); u.reg_write(UC_ARM_REG_LR,SENT)
        u.emu_start(M+syms[f],SENT,count=2000000)
        assert u.reg_read(UC_ARM_REG_PC)==SENT,(f,hex(u.reg_read(UC_ARM_REG_PC)))
        assert u.reg_read(UC_ARM_REG_SP)==sp,'sp '+f
        s.after={i:u.reg_read(UC_ARM_REG_R0+i) for i in range(13)}; return regs
    def task(s,a,phys,wimp=0):
        L1=a+0x1000; s.w(a+eq('TK_BLOCK'),L1); s.w(a+eq('TK_L1'),L1); s.w(a+eq('TK_NMB'),4)
        s.w(L1+4,(L1+2048+1024)|1); s.w(L1+2048+1024+40,phys|0x32) # MB 1, page 10
        s.w(a+eq('TK_NEXT'),s.m('MW_TASKS')); s.w(MW+eq('MW_TASKS'),a)
def unsafe(t,pages,depth,kind,sp=ST-0x200):
    b=0x480000
    for i,(l,p) in enumerate(pages):
        t.w(b+12*i,i);t.w(b+12*i+4,l);t.w(b+12*i+8,p)
    g=t.call('lost_note',sp=sp,r2=b,r3=len(pages)); assert all(t.after[i]==g[i] for i in range(13)),'lost_note keeps'
    t.w(MW+eq('MW_HDEPTH'),depth); 
    if depth==1: t.w(MW+eq('MW_HKIND'),kind)
H=eq('TK_HOLD')
def ticks(t,n):
    for _ in range(n):
        g=t.call('lost_tick'); assert t.after==g,'lost_tick keeps'
# 1: the ARMX6 case: one page above 512 MB, every worker held
t=T(); A,B=0x420000,0x430000; t.task(A,0x15000000); t.task(B,0x16000000)
t.w(SC+eq('SC_HOLD'),1); unsafe(t,[(0x6398B000,0x17000000)],1,0)
ticks(t,299); ck('no callback before 3 s',t.swis==[])
ticks(t,1); ck('callback asked at 3 s',t.swis==[0x20054]); ticks(t,5); ck('once only',len(t.swis)==1)
g=t.call('lost_cb',sp=ST-0x400); ck('deeper stack: not given up',t.m('MW_HDEPTH')==1 and t.r(SC+eq('SC_HOLD'))==1 and t.after==g)
ticks(t,1); ck('asked again',len(t.swis)==2)
g=t.call('lost_cb'); ck('registers kept',t.after==g)
ck('given up: hold 0, depth 0',t.m('MW_HDEPTH')==0 and t.r(SC+eq('SC_HOLD'))==0)
ck('neither task kept',t.r(A+H)==0 and t.r(B+H)==0 and t.e('EX_LKEPT')==0)
ck('noted',t.e('EX_LOSTN')==1 and t.e('EX_LOSTL')==0x6398B000 and t.e('EX_LOSTP')==1 and t.e('EX_LOSTT')>=300)
ck('idle workers told, table generation up',t.r(SC+eq('SC_REL'))==1 and t.r(SC+eq('SC_GEN'))==1)
# 2: a narrowed hold: only the mapping task stays
t=T(); t.task(A,0x15000000); t.task(B,0x16000000); t.w(A+H,4); unsafe(t,[(0x8000,0x15000000)],1,1); ticks(t,300); t.call('lost_release')
ck('narrowed: the mapping task kept, the other not',t.r(A+H)==8 and t.r(B+H)==0 and t.e('EX_LKEPT')==1 and t.e('EX_LOSTK')==1)
ck('narrowed: SC_HOLD untouched',t.r(SC+eq('SC_HOLD'))==0)
t.swis=[]; t.se('EX_LPEND',0); ticks(t,1); ck('kept task: callbacks go on',t.swis==[0x20054])
# 3: nested, somebody else's hold too
t=T(); t.task(A,0x15000000); t.w(SC+eq('SC_HOLD'),3); unsafe(t,[(0x8000,0x19000000)],1,0); unsafe(t,[(0x9000,0x1A000000)],2,0); t.call('lost_release')
ck('nested, both lost: both holds off, another left, every task kept',t.r(SC+eq('SC_HOLD'))==1 and t.r(A+H)==8 and t.r(A+eq('TK_LIMIT'))==0)
# 3b: a lost narrowed move, then an ordinary one inside it that ends
t=T(); t.task(A,0x15000000); t.task(B,0x16000000); t.w(A+H,4); unsafe(t,[(0x8000,0x15000000)],1,1); unsafe(t,[(0x9000,0x1A000000)],2,1); t.w(MW+eq('MW_HDEPTH'),1); t.call('lost_release')
ck('ordinary move inside a lost one: only the mapping task kept',t.r(A+H)==8 and t.r(B+H)==0)
t=T(); t.w(SC+eq('SC_HOLD'),1); unsafe(t,[(0x8000,0x15000000)],1,0,sp=ST-0x100); unsafe(t,[(0x9000,0x1A000000)],2,0,sp=ST-0x600); t.w(MW+eq('MW_HDEPTH'),1); t.se('EX_LTK',400); t.call('lost_cb',sp=ST-0x300)
ck('outer move going on after an inner one: not given up',t.m('MW_HDEPTH')==1 and t.r(SC+eq('SC_HOLD'))==1); t.call('lost_cb'); ck('... and given up once it has gone',t.m('MW_HDEPTH')==0)
# 3c: the kept task's new table. refresh replaced: V clear and bit 3 off, or V set
def mend(refok,env,wimp,page,tw):
    t=T(); t.task(A,0x15000000); t.w(A+H,8); t.w(A+eq('TK_ID'),0x15000000); t.w(A+eq('TK_WIMP'),tw); t.w(A+eq('TK_STALE'),1); t.se('EX_LKEPT',1); t.w(L2+32,page|0x32)
    code=[0xE5901000+eq('TK_HOLD'),0xE3C11008,0xE5801000+eq('TK_HOLD'),0xE328F000,0xE12FFF1E] if refok else [0xE328F201,0xE12FFF1E]
    
    R=M+syms['refresh']; o=0
    while t.r(R+o)!=0xE3A00001: o+=4      # mov r0,#1 (INREF): the check has passed
    code=([0xE1A00009]+code[:-1] if refok else code[:-1])+[0xE8BD87F0]
    for i,c in enumerate(code): t.w(R+o+4*i,c)
    old=t.intr
    def intr(u,no,_):
        pc=u.reg_read(UC_ARM_REG_PC); n=t.r(pc-4)&0xffffff; old(u,no,_)
        if n==0x20028+0 or n==syms.get('XOS_ChangeEnvironment'): u.reg_write(UC_ARM_REG_R1,M+syms['exit_h'] if env else 0); u.reg_write(UC_ARM_REG_R2,env)
        if n==0x600F2: u.reg_write(UC_ARM_REG_R0,wimp)
    t.hook=intr; return t
T_intr=T.intr
def wrap(s,u,no,x):
    if hasattr(s,'hook') and not getattr(s,'inh',0):
        s.inh=1
        try: s.hook(u,no,x)
        finally: s.inh=0
    else: T_intr(s,u,no,x)
T.intr=wrap
t=mend(1,A,0x99,0x33000000,0x99); t.call('lost_cb'); ck('mended by its exit handler, its page moved',t.r(A+H)==0 and t.r(A+eq('TK_ID'))==0x33000000 and t.e('EX_LKEPT')==0 and t.r(A+eq('TK_STALE'))==0)
t=mend(1,0,0x99,0x15000000,0x99); t.call('lost_cb'); ck('mended by its page',t.r(A+H)==0)
t=mend(1,0,0x77,0x15000000,0x99); t.call('lost_cb'); ck('another task on its old page: left alone',t.r(A+H)==8 and t.e('EX_LKEPT')==1)
t=mend(0,A,0x99,0x15000000,0x99); t.call('lost_cb'); t.swis=[]; ticks(t,100); a=list(t.swis); ticks(t,1); ck('refused: tried again after a second, not each tick',t.r(A+H)==8 and a==[] and t.swis==[0x20054])
t=mend(1,0,0x77,0x15000000,0); t.call('lost_cb'); ck('no Wimp handle, not its exit handler: left alone',t.r(A+H)==8)
t=mend(1,A,0x99,0,0x99); t.w(L2+32,0); t.call('lost_cb'); ck('no slot to read: left alone',t.r(A+H)==8 and t.e('EX_LKEPT')==1)
t=mend(1,0,0x77,0x15000000,0x99); t.call('refresh',r0=A); ck('refresh by any other way: refused in another task',t.r(A+H)==8 and t.u.reg_read(UC_ARM_REG_CPSR)>>28&1==1)
t=T(); t.task(A,0x15000000); t.task(B,0x16000000); t.w(SC+eq('SC_HOLD'),1); unsafe(t,[(0x63000000,0x17000000)],1,0); unsafe(t,[(0x9000,0x17000000)],2,0); t.w(MW+eq('MW_HDEPTH'),1); t.call('lost_release'); ck('the same page moved again inside: every task kept',t.r(A+H)==8 and t.r(B+H)==8)
# 4: big, empty, kind 2
t=T(); t.task(A,0x15000000); t.w(SC+eq('SC_HOLD'),1); unsafe(t,[(0x8000+4096*i,0x19000000) for i in range(9)],1,0); t.call('lost_release'); ck('over 4 pages: kept',t.r(A+H)==8)
t=T(); t.task(A,0x15000000); unsafe(t,[(0x1000,0x19000000)],1,2); t.call('lost_release'); ck('nothing held: SC_HOLD stays 0, none kept',t.r(SC+eq('SC_HOLD'))==0 and t.r(A+H)==0)
t=T(); t.task(A,0x15000000); t.w(SC+eq('SC_HOLD'),1); unsafe(t,[],1,0); t.call('lost_release'); ck('no pages: none kept',t.r(A+H)==0 and t.r(SC+eq('SC_HOLD'))==0)
# 5: an ordinary move
t=T(); unsafe(t,[(0x1000,0x19000000)],1,2); ticks(t,2); t.w(MW+eq('MW_HDEPTH'),0); ticks(t,1000); ck('ended moves: no callbacks',t.swis==[])
unsafe(t,[(0x1000,0x19000000)],1,2); ck('count starts again',t.e('EX_LTK')==0)
print('fails',fails); sys.exit(fails>0)
