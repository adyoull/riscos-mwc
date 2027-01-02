#!/usr/bin/env python3
# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
# s.mwcjobs -> the words in c.mwcjobs and in the BASIC library. genwords.py engine.bin
import struct,sys
w=struct.unpack('<%dI'%(len(open(sys.argv[1],'rb').read())//4),open(sys.argv[1],'rb').read())
c=',\n'.join('  '+', '.join('0x%08X'%x for x in w[i:i+6]) for i in range(0,len(w),6))
open('mwcjobs.c','w').write(open('mwcjobs.c.in').read().replace('@WORDS@',c))
v=w[:-14]		# (the last 14 are mwcj_kernel_swi's, for C only)
b='\n'.join(':'.join('EQUD &%X'%x for x in v[i:i+6]) for i in range(0,len(v),6))
import os
if os.path.exists('MWCJobs.bas.in'): open('MWCJobs.bas','w').write(open('MWCJobs.bas.in').read().replace('@WORDS@',b).replace('@N@',str(len(v))))
print(len(w),'words')

def numbered(a,b):		# BASIC text with line numbers, as BASIC likes it
    L=open(a).read().rstrip('\n').split('\n'); open(b,'w').write('\n'.join('%d%s'%(10*(i+1),l) for i,l in enumerate(L))+'\n')
numbered('MWCJobs.bas','MWCJobs,fd1'); numbered('Mandel.bas','MandelB,fd1'); numbered('TestB.bas','TestB,fd1'); numbered('ExamplesB.bas','ExamplesB,fd1')
