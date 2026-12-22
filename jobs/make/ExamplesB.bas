REM MWCJobs examples for BASIC: see the Guide. Says PASS or FAIL.
REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
ON ERROR PRINT REPORT$;" at ";ERL:END
LIBRARY "<MWCJobs$Dir>.MWCJobs"
PROCmwcj_init
bad%=0:n%=FNmwcj_cores
W%=320:H%=240:B%=16:S%=32768
DIM code% 1024,view% 32,counts% W%*H%*4,first% W%*H%*4
DIM tot% 16,file% 16,buf% B%*S%,sums% B%*4,sum0% B%*4
PROCassemble
PRINT "MWCJobs examples for BASIC: ";n%;" worker cores"
PROCfloat
PROClock
PROCswis
IF bad% THEN PRINT "FAIL" ELSE PRINT "PASS"
END

REM 1. Floating point: a row of the Mandelbrot set in VFP double precision
DEF PROCfloat
LOCAL I%,d%,t0%,t1%,t2%
view%!0=W%:view%!4=1000:view%!8=counts%
REM whole numbers with 28 bits after the point: the routine makes them VFP
view%!12=-2.25*2^28:view%!16=1.125*2^28:view%!20=3/W%*2^28
PROCmwcj_vfp(TRUE)
t0%=FNrun(vfprow%,view%,H%,-1,FALSE)
FOR I%=0 TO W%*H%*4-4 STEP 4:first%!I%=counts%!I%:counts%!I%=-1:NEXT
t1%=FNrun(vfprow%,view%,H%,0,FALSE):PROCsame
t2%=FNrun(vfprow%,view%,H%,0,TRUE):PROCsame
PROCmwcj_vfp(FALSE)
PRINT "1. VFP: core 0 ";t0%;" cs, workers ";t1%;" cs, workers and core 0 ";t2%;" cs; ";d%;" points differ"
IF d% THEN bad%+=1
ENDPROC

DEF PROCsame
FOR I%=0 TO W%*H%*4-4 STEP 4:IF first%!I%<>counts%!I% THEN d%+=1
counts%!I%=-1:NEXT
ENDPROC

REM 2. A lock: every item adds to the same total
DEF PROClock
LOCAL t0%,t1%,a%
tot%!0=0:tot%!4=0:tot%!8=mwcj_mwc%
t0%=FNrun(adding%,tot%,50000,-1,FALSE)
a%=tot%!4:tot%!4=0
t1%=FNrun(adding%,tot%,50000,0,TRUE)
PRINT "2. Lock: core 0 ";t0%;" cs, workers and core 0 ";t1%;" cs; totals ";a%;" and ";tot%!4
IF a%<>50000 OR tot%!4<>50000 OR tot%!0<>0 THEN bad%+=1
ENDPROC

REM 3. SWIs: each item reads its own part of a file and adds up its words
DEF PROCswis
LOCAL f%,I%,t0%,t1%,d%
f%=OPENOUT "<MWCJobs$Dir>.ExData"
IF f%=0 THEN PRINT "3. SWIs: can't make the file":bad%+=1:ENDPROC
FOR I%=0 TO B%*S%-4 STEP 4:buf%!I%=I%*77:NEXT
SYS "OS_GBPB",2,f%,buf%,B%*S%:CLOSE#f%
f%=OPENIN "<MWCJobs$Dir>.ExData"
file%!0=f%:file%!4=buf%:file%!8=S%:file%!12=sums%
FOR I%=0 TO B%*S%-4 STEP 4:buf%!I%=0:NEXT
t0%=FNrun(block%,file%,B%,-1,FALSE)
FOR I%=0 TO B%*4-4 STEP 4:sum0%!I%=sums%!I%:sums%!I%=0:NEXT
FOR I%=0 TO B%*S%-4 STEP 4:buf%!I%=0:NEXT
t1%=FNrun(block%,file%,B%,0,FALSE)
FOR I%=0 TO B%*4-4 STEP 4:IF sum0%!I%<>sums%!I% OR sums%!I%=0 THEN d%+=1
NEXT
CLOSE#f%:OSCLI "Remove <MWCJobs$Dir>.ExData"
PRINT "3. SWIs: core 0 ";t0%;" cs, workers ";t1%;" cs; ";d%;" of ";B%;" blocks wrong"
IF d% THEN bad%+=1
ENDPROC

DEF FNrun(r%,a%,i%,t%,w%)
LOCAL l%,t0%
t0%=FNmwcj_now
PROCmwcj_start(r%,a%,i%,t%)
IF w% THEN l%=FNmwcj_wait ELSE REPEAT l%=FNmwcj_poll(5):UNTIL l%<=0
PROCmwcj_end
IF l% THEN bad%+=1
=FNmwcj_now-t0%

DEF PROCassemble
LOCAL P%,O%
FOR O%=0 TO 2 STEP 2
P%=code%
[OPT O%
.vfprow%
STMFD R13!,{R4,R5,R14}
LDMIA R0,{R2-R4}
MUL R5,R1,R2
ADD R4,R4,R5,LSL #2
VLDR S0,[R0,#12]
VLDR S2,[R0,#16]
VLDR S4,[R0,#20]
MOV R5,#1<<28
VMOV S6,R5
VCVT.F64.S32 D3,S6
VCVT.F64.S32 D0,S0
VCVT.F64.S32 D1,S2
VCVT.F64.S32 D2,S4
VDIV.F64 D0,D0,D3
VDIV.F64 D1,D1,D3
VDIV.F64 D2,D2,D3
VMOV S6,R1
VCVT.F64.S32 D3,S6
VMUL.F64 D3,D3,D2
VSUB.F64 D1,D1,D3
MOV R5,#4
VMOV S6,R5
VCVT.F64.S32 D7,S6
MOV R5,#0
.pixel%
VMOV S6,R5
VCVT.F64.S32 D3,S6
VMUL.F64 D3,D3,D2
VADD.F64 D3,D3,D0
VMOV.F64 D4,D3
VMOV.F64 D5,D1
MOV R12,#0
.step%
VMUL.F64 D16,D4,D4
VMUL.F64 D17,D5,D5
VADD.F64 D18,D16,D17
VCMP.F64 D18,D7
VMRS APSR_nzcv,FPSCR
BGT out%
VMUL.F64 D5,D4,D5
VADD.F64 D5,D5,D5
VADD.F64 D5,D5,D1
VSUB.F64 D4,D16,D17
VADD.F64 D4,D4,D3
ADD R12,R12,#1
CMP R12,R3
BLT step%
.out%
STR R12,[R4],#4
ADD R5,R5,#1
CMP R5,R2
BLT pixel%
LDMFD R13!,{R4,R5,PC}

.adding%
STMFD R13!,{R4,R14}
MOV R4,R0
LDR R1,[R4,#8]
BL mwcj_lock%
LDR R2,[R4,#4]
ADD R2,R2,#1
STR R2,[R4,#4]
MOV R0,R4
LDR R1,[R4,#8]
BL mwcj_unlock%
LDMFD R13!,{R4,PC}

.block%
STMFD R13!,{R4-R8,R14}
MOV R6,R1
MOV R7,R0
LDR R1,[R7]
LDR R3,[R7,#8]
MUL R4,R6,R3
LDR R2,[R7,#4]
ADD R2,R2,R4
MOV R8,R2
MOV R0,#3
SWI "XOS_GBPB"
MOVVS R3,#1
CMP R3,#0
MOV R0,#0
BNE done%
LDR R3,[R7,#8]
.add%
LDR R1,[R8],#4
EOR R0,R1,R0,ROR #27
SUBS R3,R3,#4
BNE add%
.done%
LDR R1,[R7,#12]
STR R0,[R1,R6,LSL #2]
LDMFD R13!,{R4-R8,PC}
]
NEXT
SYS "OS_SynchroniseCodeAreas",1,code%,P%-4
ENDPROC
