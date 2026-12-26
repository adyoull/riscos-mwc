# Copyright (c) 2026 Andrew Youll. MIT licence
import sys,re,glob
S={}
for v,fs in (a.split('=') for a in sys.argv[1:]):
    for f in fs.split(','):
        L=open('res/bo%s.txt'%f).read().splitlines(); assert L[0].split()[1]==v,(f,L[0]); par=''
        for l in L[1:]:
            m=re.match(r'(\s*)(.+?)\s{2,}([\d.]+)\s?(.*)',l)
            if not m: continue
            n=m[2]
            if m[1]: n=par+' / '+n
            else: par=n.split(':')[0]
            S.setdefault(n,{}).setdefault(v,[]).append(float(m[3]))
vs=[a.split('=')[0] for a in sys.argv[1:]]
for n,d in S.items(): print('%-64s'%n,' | '.join('%s: %s'%(v,' '.join('%.4g'%x for x in d.get(v,[]))) for v in vs))
