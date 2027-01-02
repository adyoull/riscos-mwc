# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
# After build.sh, from the top of the repository: python3 tests/pagemap/pagemap_test.py [rounds] (needs unicorn)
# The page map (build 132): both native builds' real pmv_class, refresh, free_task, pages_safe, pmv_patch,
# grown_only and s_moved in an emulator, through random programs starting, growing, shrinking and ending
# and pages moving. After each step every page in a listed table must have its bit, and pmv_class must
# answer as it does with no map (every table searched), and as this file's own model says.
import subprocess,struct,re,sys,random
from unicorn import *; from unicorn.arm_const import *
eq={}
sys.path.insert(0, 'tests'); from source import lines       # (the whole source, mwc.s and src/)
for l in lines():
    m=re.match(r'\s+\.equ\s+(\w+),\s*(0x[0-9A-Fa-f]+|\d+)\s*(@|$)',l)
    if m: eq.setdefault(m[1],int(m[2],0))
E=lambda n:eq[n]
FREE,SLOT=0x99000000,0x98000000            # pool nodes
CODE=0x70000000                            # the module: above the pages (from &20000000), as most are on a real machine
class M:
    def __init__(s,elf,binf,cpu,big=0):
        s.y={l.split()[2]:int(l.split()[0],16)+CODE for l in subprocess.check_output(['arm-none-eabi-nm',elf],text=True).splitlines() if len(l.split())==3}
        u=s.u=Uc(UC_ARCH_ARM,UC_MODE_ARM); u.ctl_set_cpu_model(cpu); u.mem_map(0,0x100000); u.mem_map(CODE,0x100000); u.mem_write(CODE,open(binf,'rb').read())
        s.MW,s.SC,s.L2,s.L1,s.BM,s.CAM,s.BUF,s.ST=0x200000,0x210000,0x220000,0x620000,0x630000,0x660000,0x6E0000,0x6F8000
        u.mem_map(0x200000,0x500000); s.heap0=s.heap=0x800000; u.mem_map(0x800000,0x4000000)
        w=s.w; X=s.X=s.MW+E('MW_EXT')
        w(s.MW+E('MW_SC'),s.SC); w(s.MW+E('MW_L2PT'),s.L2); w(s.MW+E('MW_L1PT'),s.L1); w(s.MW+E('MW_WB'),0x640000+0x20000); w(s.MW+E('MW_NW'),3); w(s.MW+E('MW_FREQ'),1000000)
        s.WB=s.BUF+0x4000; w(s.MW+E('MW_WB'),s.WB)
        for i in range(4): w(s.WB+E('WH_D2')+4*i,s.BUF+0x5000+0x1000*i)
        s.CP,s.CX=s.BUF+0x3000,s.BUF+0x3004; w(s.CP,s.CAM); w(s.CX,0x7FFF); w(X+E('EX_CAMP'),s.CP); w(X+E('EX_CAMMAX'),s.CX); w(X+E('EX_FPNODE'),FREE); w(X+E('EX_PHMODE'),1); w(X+E('EX_BM'),s.BM)
        s.PB=0x20000                       # page n is at (PB+n)*4096
        s.pool=list(range(0x4000)); random.shuffle(s.pool); s.owner={}
        for p in range(0x8000): w(s.CAM+16*p+8,FREE if p<0x4000 else 0x97000000)
        s.gpu=set(); s.cur=None; s.slots={}; s.swap=0; s.log=[]; s.exit=(0x8888,0); s.fail=0; s.next=1
        u.hook_add(UC_HOOK_INTR,s.swi)
        for f,v in (('capture',s.capture),('wait_idle',lambda:s.R(0,0)),('ttb_drop',s.drop),('task_clean',s.clean),('kill_some',None),('app_limit',lambda:s.R(0,s.slots[s.cur]['end'])),
                    ('kept_here',None),('hold_all',None),('bump_gen',None),('bump_rel',None),('l2phys',None),('pagephys',lambda:s.R(0,s.pa(s.g(0))))):
            u.hook_add(UC_HOOK_CODE,s.ret(v),None,s.y[f],s.y[f])
        s.stopped=0; s.nested=0; s.left=[]; s.quiet=s.marked=s.sheds=0; s.cleaned=set()
        def back(u,a,n,_): s.captured(); s.flagV(0); u.reg_write(UC_ARM_REG_LR,s.got[5]); u.reg_write(UC_ARM_REG_PC,s.got[5])
        u.mem_write(0xE0000,b'\x00\x00\xa0\xe1'*2); u.hook_add(UC_HOOK_CODE,back,None,0xE0000,0xE0000)
    def w(s,a,v): s.u.mem_write(a,struct.pack('<I',v&0xFFFFFFFF))
    def r(s,a): return struct.unpack('<I',s.u.mem_read(a,4))[0]
    def g(s,i): return s.u.reg_read(UC_ARM_REG_R0+i)
    def R(s,i,v): s.u.reg_write(UC_ARM_REG_R0+i,v&0xFFFFFFFF)
    def pa(s,p): return (s.PB+p)<<12
    def flagV(s,v): c=s.u.reg_read(UC_ARM_REG_CPSR); s.u.reg_write(UC_ARM_REG_CPSR,c&~(1<<28)|v<<28)
    def ret(s,v):
        def h(u,a,n,_):
            s.flagV(0)
            s.to=0
            if v: v()
            u.reg_write(UC_ARM_REG_PC,u.reg_read(UC_ARM_REG_LR))
            if s.to: u.reg_write(UC_ARM_REG_LR,s.to)
        return h
    def alloc(s,n): a=s.heap; s.heap+=(n+4095)&~4095; assert s.heap<0x4800000; return a
    def swi(s,u,n,_):
        op=s.r(u.reg_read(UC_ARM_REG_PC)-4)&0xDFFFF; assert n==2,(n,hex(u.reg_read(UC_ARM_REG_PC)))
        V=0
        if op==0x1E and s.g(0)==6: s.R(2,s.alloc(s.g(3)))
        elif op==0x1E and s.g(0)==7: u.mem_write(s.g(2),b'\xDD'*16)
        elif op==0x40: s.R(1,0); s.R(2,0)
        elif op==0x400F2: s.R(0,s.slots[s.cur]['wimp'] if s.cur else 0)
        elif op==0x54: pass
        else: raise SystemExit('swi %x'%op)
        s.flagV(V)
    def capture(s):                        # a table of the current slot, as the real one makes
        if s.fail: s.flagV(1); return
        t=s.slots[s.cur]; mb=max(1,(t['end']+0xFFFFF)>>20); pages=(max(mb-2,0)+3>>2)+1
        a=s.alloc(pages<<12); u=s.u; u.mem_write(a,bytes(pages<<12))
        for m in range(mb):
            b=a+2048+1024*m if m<2 else a+((m-2>>2)+1<<12)+1024*(m-2&3); s.w(a+4*m,b|1)
        for i,p in enumerate(t['pages']):
            v=i+8; m=v>>8; b=a+2048+1024*m if m<2 else a+((m-2>>2)+1<<12)+1024*(m-2&3); s.w(b+4*(v&255),s.pa(p)|0x32|(p&1))   # (odd pages: XN)
        s.w(s.X+E('EX_LZPT'),0)
        if t.get('odd')==1 and mb>1: s.w(a+4*(mb-1),0x40000C02)     # a section
        if t.get('odd')==2 and mb>1: s.w(a+2048+4*200,0x50000031)  # a 64K page's entry, before the slot's first
        s.got=(a,a,mb,a|1,t['end'],s.u.reg_read(UC_ARM_REG_LR)); s.captured()
        if random.random()<.3:             # its claim of RMA: Service_MemoryMoved, so grown_only, inside refresh
            s.nested+=1; s.u.reg_write(UC_ARM_REG_LR,s.y['grown_only']); s.to=0xE0000
        else: s.to=0
    def captured(s):
        for i,x in enumerate(s.got[:5]): s.R(i,x)
    def call(s,f,**k):
        for i in range(13): s.R(i,0x700+i)
        s.R(11,s.MW); s.R(12,s.MW)
        for a,v in k.items(): s.R(int(a[1:]),v)
        u=s.u; u.reg_write(UC_ARM_REG_CPSR,0xD3); u.reg_write(UC_ARM_REG_SP,s.ST); u.reg_write(UC_ARM_REG_LR,0xF0000)
        s.before=[s.g(i) for i in range(13)]; u.emu_start(s.y[f],0xF0000,count=0)
        assert u.reg_read(UC_ARM_REG_PC)==0xF0000 and u.reg_read(UC_ARM_REG_SP)==s.ST,f
        return s.g(0)
    # the world
    def pagein(s,c,mapped=1): s.cur=c; s.w(s.L2+32,s.pa(s.slots[c]['pages'][0])|0x32 if mapped else 0)
    def take(s,n,node):
        o=[s.pool.pop() for _ in range(n)]
        for p in o: s.w(s.CAM+16*p+8,node)
        return o
    def give(s,l):
        for p in l: s.w(s.CAM+16*p+8,FREE); s.pool.append(p)
        random.shuffle(s.pool) if random.random()<.1 else None
    def tasks(s):
        a=[]; x=s.r(s.MW+E('MW_TASKS'))
        while x: a.append(x); x=s.r(x)
        return a
    def entries(s,k):
        L=s.r(k+E('TK_L1')); o=[]
        for m in range(s.r(k+E('TK_NMB'))):
            if s.r(L+4*m)&3!=1: continue
            b=L+2048+1024*m if m<2 else L+((m-2>>2)+1<<12)+1024*(m-2&3)
            for i,e in enumerate(struct.unpack('<256I',s.u.mem_read(b,1024))):
                if e&2: o.append((b+4*i,e>>12))
        return o
    def check(s):
        bm=s.u.mem_read(s.BM,0x20000)
        for k in s.tasks():
            if s.over(k): continue
            for a,p in s.entries(k): assert bm[p>>3]>>(p&7)&1,'no bit for a listed page'
    def start(s,mb):
        c=s.next; s.next+=1; n=random.randint(mb*200,mb*256)
        if n+300>len(s.pool): return
        s.slots[c]=dict(pages=s.take(n,SLOT+c*16),wimp=0x1000+c,end=0x8000+n*4096,k=0,odd=random.choice((1,2)) if random.random()<.06 else 0); s.pagein(c); s.slots[c]['k']=k=s.alloc(4096)
        s.u.mem_write(k,bytes(E('TK_SIZE'))); s.w(k+4,s.r(s.L2+32)&~0xFFF); s.w(k+E('TK_WIMP'),0x1000+c); s.w(k+E('TK_THREADS'),1)
        s.call('refresh',r0=k); s.w(k,s.r(s.MW+E('MW_TASKS'))); s.w(s.MW+E('MW_TASKS'),k)
    def stop(s,c):
        s.pagein(c); s.call('free_task',r0=s.slots[c]['k']); s.give(s.slots[c]['pages']); del s.slots[c]; s.cur=None; s.w(s.L2+32,0)
    def drop(s):                           # an idle worker leaves the table, or (stopped) doesn't
        d=s.BUF+0x6000
        if s.stopped: s.w(d+E('D2_TTBDROP'),1)
        elif s.r(d+E('D2_CURTTB'))==s.g(0): s.w(d+E('D2_CURTTB'),0)
    def clean(s): s.cleaned.add(s.r(s.g(4)+E('TK_BLOCK')))
    def shed(s,k):                         # a new program starts: a threadless record's table goes, cleaned first
        b=s.r(k+E('TK_BLOCK')); th=s.r(k+E('TK_THREADS')); hold=s.r(k+E('TK_HOLD')); on=s.stopped and b and s.r(k+E('TK_TTB'))==s.r(s.BUF+0x6000+E('D2_CURTTB'))
        mid=random.random()<.5; s.w(s.MW+E('MW_HDEPTH'),mid); s.w(s.X+E('EX_PLN'),0); s.w(s.X+E('EX_BMD'),0); h=random.choice((0,0,0,1,8)) if not hold else 0
        s.w(k+E('TK_HOLD'),hold|h); hold|=h; s.call('tk_shed',r1=k); s.w(k+E('TK_HOLD'),hold&~h); s.w(s.MW+E('MW_HDEPTH'),0); assert [s.g(i) for i in range(13)]==s.before,'tk_shed keeps'
        gone=not s.r(k+E('TK_BLOCK')); assert k in s.tasks()
        if th or hold or on or not b: assert s.r(k+E('TK_BLOCK'))==b,'a table taken from a record in use'
        else: assert gone and b in s.cleaned and s.r(b)==0xDDDDDDDD and s.over(k) and not s.r(k+E('TK_LIMIT')) and not s.r(k+E('TK_NMB')) and not s.r(k+E('TK_TTB')) and not s.r(k+E('TK_L1')) and s.r(s.X+E('EX_BMD'))==1 and (not mid or s.r(s.X+E('EX_PLN'))>E('PLMAX')); s.sheds+=1
        s.check()
    def over(s,k): return s.r(k+E('TK_STALE'))==1 and not s.r(k+E('TK_THREADS'))   # passed over, unless a worker is on it
    def leave(s,c):                        # it ends, and its record stays: no threads, no program, often marked
        t=s.slots.pop(c); s.w(t['k']+E('TK_THREADS'),0); s.w(t['k']+E('TK_STALE'),random.choice((0,1,1,2))); s.w(t['k']+E('TK_ID'),0); s.give(t['pages']); s.cur=None; s.w(s.L2+32,0)
        s.left.append(t)
    def idle(s,c):                         # a live program's last thread ends, its pages move; then it makes another (get_task first)
        t=s.slots[c]; s.w(t['k']+E('TK_THREADS'),0)
        for i in range(3): s.move(random.sample(t['pages'],random.randint(1,3)))
        if random.random()<.5: s.resize(c,random.choice((-40,30)),random.random()<.5); s.move(random.sample(s.pool,2)) if len(s.pool)>400 else 0
        if random.random()<.5: s.shed(t['k']); s.move(random.sample(t['pages'],2))   # (it runs another program)
        s.pagein(c); assert s.call('get_task')==t['k']; s.w(t['k']+E('TK_THREADS'),1); s.check()
        assert t['odd'] or {p for a,p in s.entries(t['k'])}=={s.PB+p for p in t['pages']},'a thread made, and the table is not its slot'
    def on(s,k):                           # worker 1 on record k's table (0: on none)
        s.w(s.BUF+0x6000+E('D2_CURTTB'),s.r(k+E('TK_TTB')) if k else 0)
    def resize(s,c,d,mapped):
        t=s.slots[c]; s.pagein(c,mapped)
        if d>0:
            if d+300>len(s.pool): return
            t['pages']+=s.take(d,SLOT+c*16)
        else:
            d=max(d,20-len(t['pages']))
            if d>=0: return
            s.give(t['pages'][d:]); del t['pages'][d:]
        t['end']=0x8000+4096*len(t['pages']); inref=random.random()<.2
        s.w(s.MW+E('MW_INREF'),inref); s.moved(); s.w(s.MW+E('MW_INREF'),0)   # (sometimes while a table is being made)
        k=t['k']; st=s.r(k+E('TK_STALE')); have={p for a,p in s.entries(k)}
        if st!=1: assert have<={s.PB+p for p in t['pages']},'an unmarked table maps a page its slot gave up'
        if d<0 and not mapped and random.random()<.5:      # and back to the size it was, with other pages
            s.pool=s.pool[d:]+s.pool[:d]; t['pages']+=s.take(-d,SLOT+c*16); t['end']+=-d*4096; s.moved(); s.look(c)
        return st
    def moved(s):                          # s_moved, to where it goes back (9b): stop at refresh_if_changed's return or grown_only's EQ
        u=s.u
        if s.r(s.L2+32)&3==0:              # its loop for &8000 not mapped, run on its own
            for i in range(13): s.R(i,0x700+i)
            s.R(11,s.MW); u.reg_write(UC_ARM_REG_SP,s.ST); u.reg_write(UC_ARM_REG_CPSR,0xD3)
            u.emu_start(s.y['s_moved'],s.y['s_moved']+s.go)
            assert u.reg_read(UC_ARM_REG_SP)==s.ST
        s.call('grown_only')
        if not s.u.reg_read(UC_ARM_REG_CPSR)>>30&1: s.call('refresh_if_changed')
    def look(s,c):
        s.pagein(c); t=s.slots[c]
        if random.random()<.5: s.call('refresh_if_changed')
        else: assert s.call('get_task')==t['k'] or s.fail
        if not s.fail:
            assert s.r(t['k']+E('TK_STALE'))==0,'looked at, and still marked'
            assert t['odd'] or {p for a,p in s.entries(t['k'])}=={s.PB+p for p in t['pages']},'looked at, and the table is not its slot'
    def move(s,ps):                        # Unsafe and Safe for pages ps: they go to the GPU, others take their places
        B,A=s.BUF,s.BUF+0x100; X=s.X
        for i,p in enumerate(ps):
            for j,v in enumerate((p,0x1000,s.pa(p))): s.w(B+12*i+4*j,v)
        res=[]; D=s.BUF+0x6000; was=s.r(D+E('D2_CURTTB')); s.w(D+E('D2_TTBDROP'),0)
        def world(): return any(s.r(k+E('TK_STALE'))==1 and (s.r(k+E('TK_THREADS')) or (s.stopped and was and s.r(k+E('TK_TTB'))==was)) for k in s.tasks())
        stale=world(); olds=[(k,s.r(k+E('TK_STALE'))) for k in s.tasks()]
        for bm in (0,s.BM):                # with no map (as 1.31), then with it
            s.w(X+E('EX_BM'),bm); u=s.u; s.w(D+E('D2_CURTTB'),was); [s.w(k+E('TK_STALE'),v) for k,v in olds]
            s.call('pmv_class',r2=B,r3=len(ps)); assert [s.g(i) for i in range(1,13)]==s.before[1:],'registers'
            n=s.r(X+E('EX_PLN')); res.append((s.g(0),s.r(X+E('EX_FMASK')),n,bytes(u.mem_read(X+E('EX_PL'),12*n)) if n<=E('PLMAX') else b'',tuple(s.r(k+E('TK_HOLD'))&4 for k in s.tasks())))
            if bm==0: s.call('pmv_unmark')
        assert res[0]==res[1],res
        s.check()                          # (before anything has moved)
        want=set(); live=set(ps)
        for i,p in enumerate(ps):
            for k in s.tasks():
                if s.over(k): continue     # (marked before, or just now, as the page is in the free pool)
                if s.PB+p in [e for a,e in s.entries(k)]: want.add(k)
        for k,v in olds:
            if s.over(k) and v!=1: assert k not in [t['k'] for t in s.slots.values()],'a live program marked'; s.marked+=1
        if any(s.over(k) and s.r(k+E('TK_BLOCK')) for k in s.tasks()): assert res[0][1]==0xFFFFFFFF,'an ended program\'s page not cleaned'
        elif res[0][0]==2: assert res[0][1]==0
        kind=res[0][0]; s.quiet+=not stale and any(v==1 for k,v in olds)
        if stale: assert kind==0
        elif kind: assert kind==(1 if want else 2) and res[0][4]==tuple(4*(k in want) for k in s.tasks())
        else:                              # every worker: only for an odd entry, or a page neither free nor in a table that's searched
            seen={e for k in s.tasks() if not s.over(k) for a,e in s.entries(k)}
            assert any(t['odd'] for t in list(s.slots.values())+s.left) or any(s.r(s.CAM+16*p+8)!=FREE and s.PB+p not in seen for p in ps),'held for no reason'
        s.kinds[kind]=s.kinds.get(kind,0)+1
        for p in ps:                       # (not its own replacement)
            if p in s.pool: s.pool.remove(p); s.pool.insert(0,p)
        new=s.take(len(ps),FREE) if len(s.pool)>len(ps)+300 else None
        if new is None: s.call('pmv_unmark'); return
        for i,p in enumerate(new):
            for j,v in enumerate((p,0x1000,s.pa(p))): s.w(A+12*i+4*j,v)
        for p,q in zip(ps,new):            # q takes p's place in the world
            node=s.r(s.CAM+16*p+8); s.w(s.CAM+16*q+8,node); s.w(s.CAM+16*p+8,0x96000000)
            for t in s.slots.values(): t['pages']=[q if x==p else x for x in t['pages']]
            if p in s.pool: s.pool.remove(p); s.pool.append(q)
            s.gpu.add(p)
        done=0
        if kind==1 and random.random()<.7: s.call('pmv_patch',r2=len(ps),r3=B,r4=A); done=s.u.reg_read(UC_ARM_REG_CPSR)>>30&1
        if not done and kind!=2: s.call('pages_safe',r2=len(ps),r3=B,r4=A)
        s.call('pmv_unmark')
        for k in s.tasks(): assert s.over(k) or not {e for a,e in s.entries(k)}&{s.PB+p for p in ps},'an old page left in a table'
    def ungpu(s,n):
        for p in random.sample(sorted(s.gpu),min(n,len(s.gpu))): s.gpu.discard(p); s.give([p])
def run(name,elf,binf,cpu,rounds):
    random.seed(7); m=M(elf,binf,cpu); m.kinds={}
    code=open(binf,'rb').read(); m.go=m.y['s_moved']-CODE; o=m.go
    # where s_moved's loop ends: its "bl grown_only"
    while True:
        i=struct.unpack('<I',code[o:o+4])[0]
        if i>>24==0xEB and o+8+4*((i&0xFFFFFF)-(1<<24 if i>>23&1 else 0))==m.y['grown_only']-CODE: break
        o+=4
    m.go=o+CODE-m.y['s_moved']
    n={}; tot=[0,0]
    for i in range(rounds):
        if m.heap>0x3800000:               # start again: fresh memory
            tot[0]+=m.r(m.X+E('EX_BMN')); tot[1]+=m.r(m.X+E('EX_BMR')); k=m.kinds; g=m.go; m=M(elf,binf,cpu); m.kinds=k; m.go=g
        c=random.choice(list(m.slots)) if m.slots else None; q=random.random()
        if c is None or (q<.05 and len(m.slots)<5): e='start'; m.start(random.randint(1,6))
        elif q<.07: e='stop'; m.stop(c)
        elif q<.08 and len(m.left)<4 and not m.slots[c]['odd']: e='ended, record left'; m.leave(c)
        elif q<.11: e='a program starts'; m.stopped=random.random()<.3; m.on(random.choice(m.tasks()+[0])); [m.shed(k) for k in m.tasks()]; m.stopped=0; m.on(0)
        elif q<.13: m.idle(c); e='between jobs'
        elif q<.15: e='worker on a table'; m.stopped=random.random()<.5; m.on(random.choice(m.tasks()+[0,0])); m.move(random.sample([x[1]-m.PB for k in m.tasks() if m.r(k+E('TK_TTB'))==m.r(m.BUF+0x6000+E('D2_CURTTB')) for x in m.entries(k)] or m.pool,2)) if len(m.pool)>400 else 0; m.stopped=0; m.on(0)
        elif q<.22: mp=random.random()<.6; e='grow'+('' if mp else ' unmapped')+' %s'%m.resize(c,random.randint(1,300),mp)
        elif q<.28: mp=random.random()<.6; e='shrink'+('' if mp else ' unmapped')+' %s'%m.resize(c,-random.randint(1,300),mp)
        elif q<.36: e='look'; m.look(c)
        elif q<.38: m.fail=1; e='grow, no memory'; m.resize(c,20,1); m.look(c); m.fail=0
        elif q<.5: e='gpu gives back'; m.ungpu(200)
        elif q<.62: e='move slot pages'; m.move(random.sample(m.slots[c]['pages'],random.randint(1,4)))
        elif q<.66: e='move both'; m.move([random.choice(m.slots[c]['pages']),m.pool[0]]) 
        else:
            e='move free pages'
            for _ in range(5):
                if len(m.pool)>400: m.move(random.sample(m.pool,random.randint(1,4)))
        n[e]=n.get(e,0)+1; m.check()
    print(name,'PASS'); print('  steps',n); print('  answers (0 every worker, 1 some, 2 none)',m.kinds,'; map answered',tot[0]+m.r(m.X+E('EX_BMN')),'made again',tot[1]+m.r(m.X+E('EX_BMR')),'; memory moved inside refresh',m.nested,'; moves not held for a record with no threads',m.quiet,'; records found out of date',m.marked,'; tables given back',m.sheds)
def speed(name,elf,binf,cpu):              # bits left over cost one search between them, not one each
    random.seed(3); m=M(elf,binf,cpu); m.kinds={}
    while len(m.slots)<2: m.start(4)
    for t in m.slots.values(): t['odd']=0; m.look([c for c in m.slots if m.slots[c] is t][0])
    c=list(m.slots)[0]; N=lambda:m.r(m.X+E('EX_BMN')); out=m.slots[c]['pages'][:200]
    for p in out: m.move([p])
    m.ungpu(1000); m.pool=[p for p in m.pool if p not in out]+out[:]; a=N(); random.seed(4)
    for p in out: m.pool.insert(0,m.pool.pop(m.pool.index(p))); m.move([p])
    assert N()-a>=199,N()-a
    m.stop(c); m.w(m.X+E('EX_BMODD'),1); a=N()             # a table with an odd entry has gone
    for p in random.sample(m.pool,50): m.move([p])
    assert N()-a>=49,N()-a
    for odd in (1,2):                      # a listed table with a section or a 64K page: never answered by the map
        c=list(m.slots)[0]; m.slots[c]['odd']=odd; m.pagein(c); m.w(m.slots[c]['k']+E('TK_STALE'),1); m.look(c); a=N(); m.w(m.X+E('EX_BM'),m.BM)
        assert m.r(m.X+E('EX_BMODD'))==1; m.move([m.pool[0]]); assert N()==a
    m.slots[c]['odd']=0; m.w(m.slots[c]['k']+E('TK_STALE'),1); m.look(c)
    m.start(4); c=list(m.slots)[-1]; m.slots[c]['odd']=0; m.look(c); random.seed(5)   # an ended program's record: its old pages cost one search
    old=m.slots[c]['pages'][:200]; m.leave(c); m.w(m.left[-1]['k']+E('TK_STALE'),0); a=N(); b=m.r(m.X+E('EX_BMR'))
    for p in old: m.move([p])
    assert N()-a>=198 and m.r(m.X+E('EX_BMR'))-b<=1,(N()-a,m.r(m.X+E('EX_BMR'))-b)
    m.start(4); c=list(m.slots)[-1]; m.slots[c]['odd']=0; m.look(c)                 # and one marked already
    old=m.slots[c]['pages'][:200]; m.leave(c); m.w(m.left[-1]['k']+E('TK_STALE'),1); m.w(m.X+E('EX_BMD'),0); a=N()
    for p in old: m.move([p])
    assert N()-a>=198,N()-a
    k=list(m.slots.values())[0]['pages'][5]; m.w(m.X+E('EX_BMD'),0)   # the same page twice in one move
    for i in range(2):
        for j,v in enumerate((k,0x1000,m.pa(k))): m.w(m.BUF+12*i+4*j,v)
    m.w(m.X+E('EX_BM'),m.BM); m.call('pmv_class',r2=m.BUF,r3=2); m.check(); print(name,'left-over bits PASS')
def growth(name,elf,binf,cpu):             # another area grows (the RMA, the heap, *Copy's): no table is made inside that, and a marked one is made after
    random.seed(3); m=M(elf,binf,cpu); m.kinds={}
    while not m.slots: m.start(4)
    t=m.slots[1]; t['odd']=0; k=t['k']; m.w(k+E('TK_WIMP'),0); t['wimp']=0; pw=m.BUF+0x3100; m.w(pw,m.MW); L=m.X+E('EX_LZSV'); n=[0]
    m.u.hook_add(UC_HOOK_CODE,lambda u,a,z,_:n.__setitem__(0,n[0]+1),None,m.y['capture'],m.y['capture'])
    def moved(area): h=n[0]; m.call('mod_service',r0=65536,r1=0x4E,r2=area,r12=pw); return n[0]-h
    m.pagein(1); assert moved(1)==0
    end=t['end']; t['end']=0x8000; m.w(m.L2+32,0); moved(200); t['end']=end; assert m.r(k+E('TK_STALE'))==1   # nothing paged in: marked
    m.pagein(1); assert [moved(1),moved(0),moved(200)]==[0,0,0] and m.r(k+E('TK_STALE'))==1 and m.r(L)==0
    I=m.MW+E('MW_INREF'); A=m.X+E('EX_ASK'); m.w(I,1); m.w(L,1); moved(1); assert m.r(L)==1   # inside our own: the outer one's mark stays
    m.w(I,0); moved(1); assert m.r(L)==0                    # left by an abort: cleared
    asked=[0]; cb=m.u.hook_add(UC_HOOK_CODE,lambda u,a,z,_:asked.__setitem__(0,asked[0]+1),None,m.y['addcb_any'],m.y['addcb_any'])
    assert m.r(A)==1; m.call('tick_h',r12=m.MW); assert asked[0]==1 and m.r(A)==0; m.call('tick_h',r12=m.MW); assert asked[0]==1   # the ticker asks for a check, once
    m.u.hook_del(cb)
    h=n[0]; m.look(1); assert n[0]==h+1 and m.r(k+E('TK_STALE'))==0; print(name,'other areas growing PASS')
def cost(name,elf,binf,cpu):               # Strada's case: a 390 MB slot, 64 MB for the GPU, instructions a page
    m=M(elf,binf,cpu); m.kinds={}; m.PB=0; N=390*256
    s=m; s.w(s.CX,0x7FFFFFFF); t=dict(pages=[0x40000+i for i in range(N)],wimp=0x1001,end=0x8000+N*4096); s.slots[1]=t; s.cur=1; s.w(s.L2+32,s.pa(0x40000)|0x32)
    k=s.alloc(4096); s.u.mem_write(k,bytes(4096)); s.w(k+E('TK_WIMP'),0x1001); s.w(k+4,s.pa(0x40000))
    cnt=[0]; h=s.u.hook_add(UC_HOOK_CODE,lambda u,a,z,_:cnt.__setitem__(0,cnt[0]+1))
    s.call('refresh',r0=k); s.w(s.MW+E('MW_TASKS'),k); c=[cnt[0]]
    for j,v in enumerate((100,0x1000,s.pa(100))): s.w(s.BUF+4*j,v)
    for bm in (0,s.BM):
        s.w(s.X+E('EX_BM'),bm); cnt[0]=0; assert s.call('pmv_class',r2=s.BUF,r3=1)==2; c.append(cnt[0])
    print(name,'instructions: pmv_class for a free page, 390 MB slot: %d with every table searched, %d with the map; new table %d'%(c[1],c[2],c[0]))
R=int(sys.argv[1]) if len(sys.argv)>1 else 3000
for a in (('A9','build/a9.elf','dist/MWC-A9,ffa',UC_CPU_ARM_CORTEX_A9),('Pi','build/pi.elf','dist/MWC,ffa',UC_CPU_ARM_CORTEX_A15)):
    run(*a,R); speed(*a); growth(*a); cost(*a)
