# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
# After build.sh, from the top of the repository: python3 tests/deadserve/deadserve_test.py (needs unicorn)
# The real code of both native builds, in an emulator: a program that ends in
# the middle of a SWI core 0 runs for its worker, and the next in its memory
import subprocess,struct,re,sys
from unicorn import *; from unicorn.arm_const import *
eq={}
sys.path.insert(0, 'tests'); from source import lines       # (the whole source, mwc.s and src/)
for l in lines():
    m=re.match(r'\s+\.equ\s+(\w+),\s*(0x[0-9A-Fa-f]+|\d+)\s*(@|$)',l)
    if m: eq.setdefault(m[1],int(m[2],0))
def go(name,elf,binf,cpu,new,start=0):       # start: the page at &8000 as the next program starts (0: not mapped)
    y={l.split()[2]:int(l.split()[0],16) for l in subprocess.check_output(['arm-none-eabi-nm',elf],text=True).splitlines() if len(l.split())==3}
    u=Uc(UC_ARCH_ARM,UC_MODE_ARM); u.ctl_set_cpu_model(cpu); u.mem_map(0,0x100000); u.mem_write(0,open(binf,'rb').read())
    MW,SC,L2,HEAP,ST=0x200000,0x210000,0x220000,0x300000,0x400000; u.mem_map(0x200000,0x400000)
    w=lambda a,v:u.mem_write(a,struct.pack('<I',v&0xFFFFFFFF)); r=lambda a:struct.unpack('<I',u.mem_read(a,4))[0]
    E=lambda n:eq[n]
    st=dict(heap=HEAP,freed=[],exit=(0x8888,0),sig=1,cb=0,wimp=0,limit=0x400000,caps=0,log=[])
    w(MW+E('MW_IMG'),y['wk_start']); w(MW+E('MW_SC'),SC); w(MW+E('MW_L2PT'),L2); w(SC+E('SC_MASK'),255); w(MW+E('MW_FREQ'),1000000)
    w(0xE0000,MW)
    def swi(u,n,_):
        if n!=2: st['log'].append('exc %d at %x'%(n,u.reg_read(UC_ARM_REG_PC))); u.emu_stop(); return
        pc=u.reg_read(UC_ARM_REG_PC); op=struct.unpack('<I',u.mem_read(pc-4,4))[0]&0xDFFFF; R=lambda i:u.reg_read(UC_ARM_REG_R0+i); S=lambda i,v:u.reg_write(UC_ARM_REG_R0+i,v&0xFFFFFFFF)
        V=0
        if op==0x40:
            o=st['exit']
            if R(1): st['exit']=(R(1),R(2))
            S(1,o[0]); S(2,o[1])
        elif op==0x400F2: S(0,st['wimp'])
        elif op==0x1E and R(0)==6: S(2,st['heap']); st['heap']+=(R(3)+79)&~63; assert st['heap']<ST
        elif op==0x1E and R(0)==7: st['freed'].append(R(2)); u.mem_write(R(2),b'\xDD'*8)
        elif op==0x5C: S(0,0x8000); S(1,st['limit']-0x8000)
        elif op==0x10: S(1,st['limit'])
        elif op==0x54: st['cb']+=1
        elif op==0x5F: pass
        else: st['log'].append('swi %x'%op)
        c=u.reg_read(UC_ARM_REG_CPSR); u.reg_write(UC_ARM_REG_CPSR,(c&~(1<<28))|V<<28)
    u.hook_add(UC_HOOK_INTR,swi)
    def ret(v=None):
        def h(u,a,s,_):
            if v: v()
            u.reg_write(UC_ARM_REG_PC,u.reg_read(UC_ARM_REG_LR))
        return h
    def cap():
        st['caps']+=1; b=st['heap']; st['heap']+=4096
        for i,x in enumerate((b,b,4,st['sig'],st['limit'])): u.reg_write(UC_ARM_REG_R0+i,x)
        c=u.reg_read(UC_ARM_REG_CPSR); u.reg_write(UC_ARM_REG_CPSR,c&~(1<<28))
    def idle(): u.reg_write(UC_ARM_REG_R0,0)
    for f,v in(('capture',cap),('wait_idle',idle),('ttb_drop',None),('task_clean',None),('lost_clean',None),('serve_body',None),('c0_forget',None)):
        u.hook_add(UC_HOOK_CODE,ret(v),None,y[f],y[f])
    def call(f,sp=ST+0x1000,**k):
        for i in range(13): u.reg_write(UC_ARM_REG_R0+i,0x700+i)
        for a,v in k.items(): u.reg_write(UC_ARM_REG_R0+int(a[1:]),v)
        u.reg_write(UC_ARM_REG_CPSR,0x13); u.reg_write(UC_ARM_REG_SP,sp); u.reg_write(UC_ARM_REG_LR,0xF0000)
        u.emu_start(y[f],0xF0000,count=200000)
        assert u.reg_read(UC_ARM_REG_PC)==0xF0000,(f,hex(u.reg_read(UC_ARM_REG_PC)),st['log']); assert u.reg_read(UC_ARM_REG_SP)==sp; assert not st['log'],st['log']
        return u.reg_read(UC_ARM_REG_R0)
    page=lambda p:w(L2+32,p|0x3E if p else 0)
    def tasks():
        a=[];x=r(MW+E('MW_TASKS'))
        while x: a.append(x); x=r(x)
        return a
    def thread(tk,state):
        t=st['heap']; st['heap']+=2048; u.mem_write(t,b'\0'*2048); w(t+E('T_TASK'),tk); w(t+E('T_STATE'),state); w(t+E('T_LINK'),r(MW+E('MW_THREADS'))); w(MW+E('MW_THREADS'),t); w(t+E('T_TTB'),r(tk+E('TK_TTB')))
        w(SC+E('SC_LIVE'),r(SC+E('SC_LIVE'))+1); w(tk+E('TK_THREADS'),r(tk+E('TK_THREADS'))+1); return t
    newapp=lambda sp=ST+0x1000: call('mod_service',sp,r1=0x2A,r12=0xE0000)
    def runcb():
        if st['cb']: st['cb']=0; w(MW+E('MW_CBPEND'),0); call('serve',ST+0x1F00,r11=MW); return 1
    out=[]
    # a program that isn't in the desktop, with a thread, dies in a served SWI, its own exit handler back in place
    page(0x5000000); A=call('get_task',r11=MW); T=thread(A,7); w(A+E('TK_FENTRY'),0x46470); T2=thread(A,2); w(T2+E('T_WADDR'),0x9000); w(T2+E('T_NEXT'),0); w(SC+E('SC_WAITHEAD'),T2); assert r(A+E('TK_TTB'))==1
    w(MW+E('MW_SERVING'),T); w(MW+E('MW_INSRV'),ST+0x1EF8); st['exit']=(0x9999,0)
    # others: a desktop task and a parked one
    page(0x6000000); st['wimp']=0x1234; W=call('get_task',r11=MW); st['wimp']=0; page(0x7000000); K=call('get_task',r11=MW); w(K+E('TK_HOLD'),1); st['exit']=(0x9999,0)
    page(start); newapp(); runcb()
    if new: assert A not in tasks(),'the dead program has left its record'
    page(0x5000000); st['sig']=2
    B=call('get_task',r11=MW)
    out.append(('the dead thread is ended, live count',r(SC+E('SC_LIVE')),0)); out.append(('the new program has its own table',r(B+E('TK_TTB')),2)); out.append(('and none of the old settings',r(B+E('TK_FENTRY')),0))
    if new:
        assert W in tasks() and K in tasks() and r(W+E('TK_NEW'))==0 and r(K+E('TK_NEW'))==0 and A in st['freed'] and T in st['freed'] and T2 in st['freed'] and r(SC+E('SC_WAITHEAD'))==0
        assert r(B+E('TK_NEW'))==0 and st['exit'][1]==B
        c=st['caps']; assert call('get_task',r11=MW)==B and st['caps']==c          # not again
        # a live program: another starts elsewhere, MWC can't name it: only a new table, threads kept
        t2=thread(B,1); w(B+E('TK_FENTRY'),0x9000); page(0); e=st['exit']; st['exit']=(0x9999,0); newapp(); assert r(B+E('TK_NEW'))==1; st['exit']=e; page(0x5000000); st['sig']=3
        assert call('get_task',r11=MW)==B and r(t2+E('T_TTB'))==3 and r(t2+E('T_STATE'))==1 and r(B+E('TK_FENTRY'))==0x9000 and r(B+E('TK_NEW'))==0
        # the same, its handler not MWC's just now: threads alive, so kept
        page(0); st['exit']=(0x9999,0); newapp(); page(0x5000000); st['sig']=4; assert call('get_task',r11=MW)==B and r(t2+E('T_TTB'))==4 and r(t2+E('T_STATE'))==1
        # serving first: refreshed once, still to be looked at
        page(0); newapp(); page(0x5000000); st['sig']=5; c=st['caps']; call('refresh_if_changed',r11=MW); call('refresh_if_changed',r11=MW); assert st['caps']==c+1 and r(B+E('TK_NEW'))==2 and r(t2+E('T_TTB'))==5
        # a SWI really being served starts a program: its thread stays, and a callback inside it only notes it
        t3=thread(B,7); w(MW+E('MW_SERVING'),t3); w(MW+E('MW_INSRV'),ST+0x1EF8); page(0); newapp(ST+0x1000); w(MW+E('MW_CBPEND'),0); call('serve',ST+0x800,r11=MW)
        assert r(t3+E('T_STATE'))==7 and r(MW+E('MW_SERVING'))==t3 and r(MW+E('MW_CBAGAIN'))==1; w(MW+E('MW_CBPEND'),0); st['cb']=0
        # a thread asking (served): never freed under it
        page(0x5000000); st['sig']=6; assert call('get_task',ST+0x900,r11=MW)==B and r(t3+E('T_STATE'))==7 and r(t3+E('T_TTB'))==6
        # a TaskWindow program, its SVC stack put away in a served SWI: a callback near the top of the stack, a program starting
        w(t3+E('T_STATE'),4); st['wimp']=0x4321; page(0x9000000); X=call('get_task',r11=MW); st['wimp']=0; t4=thread(X,7); w(MW+E('MW_SERVING'),t4); w(MW+E('MW_INSRV'),ST+0x1E00)
        page(0); st['exit']=(0x9999,0); newapp(); assert runcb(); assert r(t4+E('T_STATE'))==7 and X in tasks() and r(X+E('TK_DEAD'))==0 and r(X+E('TK_NEW'))==0; w(t4+E('T_STATE'),4)
        # the program gets over the crash: the thread goes, its record and its others stay
        page(0x5000000); st['exit']=(y['exit_h'],B); t5=thread(B,7); w(MW+E('MW_SERVING'),t5); w(MW+E('MW_INSRV'),ST+0x1EF8); w(MW+E('MW_CBPEND'),0); call('serve',ST+0x1F00,r11=MW)
        assert r(t5+E('T_STATE'))==4 and r(t2+E('T_STATE'))==1 and r(B+E('TK_DEAD'))==1; st['sig']=7; assert call('get_task',r11=MW)==B and r(B+E('TK_DEAD'))==0 and r(t2+E('T_STATE'))==1 and B in tasks()
        # a survivor that polls the Wimp (its threads made before Wimp_Initialise), then another starts while it's paged out: kept
        w(B+E('TK_DEAD'),1); w(MW+E('MW_ANYDEAD'),1); w(MW+E('MW_CBPEND'),0); st['cb']=0; w(MW+E('MW_DEFER'),0); w(MW+E('MW_SERVING'),0); w(MW+E('MW_INSRV'),0)
        call('pfilt',r2=0x777,r12=MW); assert r(B+E('TK_DEAD'))==0 and [u.reg_read(UC_ARM_REG_R0+i) for i in range(12)]==[0x700,0x701,0x777]+list(range(0x703,0x70C)); page(0); e=st['exit']; st['exit']=(0x9999,0); newapp(); call('serve',ST+0x1F00,r11=MW); assert B in tasks() and r(t2+E('T_STATE'))==1 and r(MW+E('MW_ANYDEAD'))==0; st['exit']=e; page(0x5000000); w(B+E('TK_NEW'),0); w(MW+E('MW_CBPEND'),0); st['cb']=0
        w(B+E('TK_DEAD'),1); w(B+E('TK_WIMP'),0x777); w(MW+E('MW_ANYDEAD'),1); page(0); st['exit']=(0x9999,0); newapp(); runcb(); assert B in tasks() and r(t2+E('T_STATE'))==1; w(B+E('TK_WIMP'),0); w(B+E('TK_NEW'),0)
        # its own exit handler over MWC's, no program started since: kept
        page(0x5000000); st['sig']=8; assert call('get_task',r11=MW)==B and r(t2+E('T_STATE'))==1 and r(t2+E('T_TTB'))==8
        w(B+E('TK_DEAD'),0); w(MW+E('MW_ANYDEAD'),0); st['cb']=0; w(MW+E('MW_CBPEND'),0); st['exit']=(y['exit_h'],B)
        # not refreshed inside the kernel's change of the slot
        w(B+E('TK_NEW'),1); w(MW+E('MW_EXT')+E('EX_LZSV'),1); c=st['caps']; call('refresh_if_changed',r11=MW); assert st['caps']==c and r(B+E('TK_NEW'))==1; w(MW+E('MW_EXT')+E('EX_LZSV'),0)
        # stale_serve (a task closing) ends it as well
        t6=thread(B,7); w(MW+E('MW_SERVING'),t6); w(MW+E('MW_INSRV'),ST+0x900); call('stale_serve',ST+0x1000,r11=MW); assert r(t6+E('T_STATE'))==4 and r(MW+E('MW_SERVING'))==0
        # a program that has ended with its record left (its own exit handler back, no thread): its table goes as another starts, whichever way
        # that one's page is; the record stays, a live thread's or a parked one's table too, and get_task makes it a new one
        w(MW+E('MW_SERVING'),0); w(MW+E('MW_INSRV'),0)
        for at in (0,0xB000000):
            for x in (t2,): w(x+E('T_STATE'),1)
            page(0xC000000); st['exit']=(0x9999,0); L=call('get_task',r11=MW); bl=r(L+E('TK_BLOCK')); kb=r(K+E('TK_BLOCK')); lb=r(B+E('TK_BLOCK')); assert bl and lb and r(B+E('TK_THREADS'))
            st['exit']=(0x9999,0); page(at); newapp(); assert L in tasks() and r(L+E('TK_BLOCK'))==0 and bl in st['freed'] and r(L+E('TK_STALE'))==1
            assert r(K+E('TK_BLOCK'))==kb and r(B+E('TK_BLOCK'))==lb
            page(0xC000000); M2=call('get_task',r11=MW); assert r(M2+E('TK_BLOCK')) and r(M2+E('TK_STALE'))==0 and r(M2+E('TK_LIMIT'))==st['limit']; st['exit']=(0x9999,0); page(0xC000000); newapp(); assert M2 not in tasks()
        # get_task from a parked parent's child, a known page: as before
        w(MW+E('MW_SERVING'),0); w(MW+E('MW_INSRV'),0); page(0x7000000); newapp(); assert K in tasks()
        page(0x6000000); newapp(); assert W not in tasks()
        ok=all(a==b for _,a,b in out); print(name,'PASS' if ok else 'FAIL')
    print(name,'; '.join('%s: %d%s'%(n,a,'' if a==b else ' WRONG, %d wanted'%b) for n,a,b in out))
A9,PI=UC_CPU_ARM_CORTEX_A9,UC_CPU_ARM_CORTEX_A15
for at,where in ((0,', &8000 not mapped'),(0xA000000,', &8000 mapped')):
    go('A9'+where,'build/a9.elf','dist/MWC-A9,ffa',A9,1,at); go('Pi'+where,'build/pi.elf','dist/MWC,ffa',PI,1,at)
