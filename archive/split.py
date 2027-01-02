# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
# Cuts a single-file mwc.s (1.35 or before) into mwc.s and src/: python3 split.py OUTDIR,
# in the folder that has mwc.s. It cuts just before the routines named below, and stops
# if a cut would be inside a conditional or a macro. Build both and compare them after.
import re,os,sys
if len(sys.argv)!=2: sys.exit('python3 split.py OUTDIR')
for f in ('mwc.s','src'):
    if os.path.lexists(os.path.join(sys.argv[1],f)): sys.exit(os.path.join(sys.argv[1],f)+' is there already')
L=open('mwc.s',encoding='utf-8').read().split('\n')
if L[-1]=='': L.pop()
if any('.include "src/' in l for l in L): sys.exit('mwc.s is split already')
lab={}
for i,l in enumerate(L):
    m=re.match(r'([A-Za-z_]\w*):',l)
    if m: lab.setdefault(m[1],i)
depth=[0]*(len(L)+1); d=0
for i,l in enumerate(L):
    depth[i]=d; c=l.split('@')[0]
    if re.search(r'^\s*\.(if\w*|macro|rept|irp\w*)\b',c): d+=1
    if re.search(r'^\s*\.(endif|endm|endr)\b',c): d-=1
depth[len(L)]=d; assert d==0
def sect(title):
    for i,l in enumerate(L):
        if l.startswith('@ =====') and L[i+1].startswith('@ '+title): return i
    sys.exit(title)
def at(x):
    if isinstance(x,int): return x
    if x.startswith('='): return sect(x[1:])
    i=lab[x]; j=i
    while depth[i]: i-=1
    if j-i>12: print('note:',x,'moved up',j-i)
    while i and (L[i-1].startswith('@') or re.match(r'\s+@',L[i-1]) or L[i-1].strip()=='' ): i-=1
    while L[i].strip()=='': i+=1
    return i
def find(s): return next(i for i,l in enumerate(L) if l.startswith(s))
P=[
('platform',find('@ ---- (b61) the platform layer'),'macros for what differs between the Pi and the i.MX6: the counter, the timer and divides'),
('defs',find('        .include "build/version.inc"'),'the SWI and error bases, SWI numbers, the layout of every block (workspace, scheduler, cores, threads, tasks), and the shared macros'),
('module','=Module header','the module header, its SWI names, *Commands and their help, the error blocks, and which Pi this is'),
('init','=Initialisation','starting the module: the checks, the workspace and the system variables'),
('init-a9','a9_tminit','i.MX6 only: its timers, errata, clock rate, and the counter emulation'),
('start-cores','find_workers','starting the other cores, or taking them over from an older MWC'),
('filters','filter_on','the Wimp filters, the time core 0 has for its threads, and MWC_ReadCore0'),
('final','=Finalisation','stopping the module'),
('print','=Shared helpers (core 0)','core 0: printing, and finding a task or thread'),
('tasks','wait_idle','core 0: stopping threads, and what is done when a program ends'),
('tables','l2loc','core 0: the private page table each program with threads has'),
('page-moves','pages_safe','core 0: pages RISC OS moves or takes while threads run'),
('hub','=The hub: core 0','core 0: the doorbell, callbacks, and the checks before RISC OS can be called'),
('serve','serve','core 0: running SWIs for the worker cores'),
('pace','defer','core 0: how much of its time the worker cores get, and its ticker'),
('swis','=SWIs (core 0)','MWC_ SWIs made on core 0'),
('service','=Service calls','the service calls MWC answers'),
('info','=*Commands','*MWCInfo, and the ticker that runs every 2 cs'),
('commands','cmd_kill','*MWCKill, *MWCWatchdog, *MWCDoorbell, *MWCL2Prefetch and *MWCClockHold'),
('clock-a9','volt_raise','the i.MX6: the clock cap and the supply voltage with their *Commands, and the L2 prefetch (on a Pi the commands only say no)'),
('watch','cmd_watch','*MWCWatch, *MWCHist, *MWCProbe and the watchdog, on core 0'),
('worker','=The worker image','the worker cores: where they start, choosing a thread, and running it'),
('sched','sc_lock','the scheduler, which every core shares: the queue, futexes and deadlines'),
('worker-swis','wk_exit','the worker cores: SWIs done there, and sending the rest to core 0'),
('worker-faults','tfchk','the worker cores: aborts, interrupts and the slice, and cleaning caches'),
('wd-screen','wd_check','the worker cores: the watchdog and the report it draws'),
('worker-a9','a9_gtva','i.MX6 only, every core: the L2 cache, doorbells, timers and divides'),
('stage1','wk_end','the first code another core runs'),
]
cuts=[at(p[1]) for p in P]+[len(L)]
assert cuts==sorted(cuts),cuts
for p,c in zip(P,cuts):
    if depth[c]: sys.exit('%s: cut at %d is inside a conditional or macro'%(p[0],c+1))
head=L[:cuts[0]]
out=sys.argv[1]
os.makedirs(out+'/src',exist_ok=True)
blk=[i for i in range(cuts[0],cuts[1]) if re.match(r'\s+\.equ (BUILD|VERSION),',L[i])]; assert len(blk)==2
moved=[L[i] for i in blk]
inc=[]
for k,p in enumerate(P):
    body=[L[i] for i in range(cuts[k],cuts[k+1]) if i not in blk]
    while body and body[-1].strip()=='': body.pop()
    open(f'{out}/src/{p[0]}.s','w',encoding='utf-8').write('\n'.join([f'@ MWC, {p[0]}.s: {p[2]}.','@ Part of mwc.s, which includes it. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).','']+body)+'\n')
    inc.append('        .include "src/%s.s"%s@ %s'%(p[0],' '*(16-len(p[0])),p[2])); print('%-14s %5d'%(p[0],len(body)),L[cuts[k]][:70])
while head[-1].strip()=='': head.pop()
open(out+'/mwc.s','w',encoding='utf-8').write('\n'.join(head+['']+moved+['',
'@ The source, in the order it is assembled. The order matters: the worker image (worker.s to',
'@ worker-a9.s) is copied and run as one block, and the literal pools follow the code that uses them.']+inc)+'\n')
