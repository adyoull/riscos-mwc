REM MWCTest52 (MWC 1.20): MWC_CacheOp 4 cleans every core's L1 data cache;
REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
REM and the L2 operations of threads beside RISC OS's own whole-cache cleans.
REM 1: a thread writes a page and keeps running, so the page stays in its
REM core's L1. Core 0 cleans the whole cache (OS_MMUControl), with and
REM without MWC_CacheOp 4 first, and reads the page from memory, uncached.
REM 2: how long MWC_CacheOp 4 takes. 3: threads clean by address (the L2 too)
REM while core 0 cleans everything, over and over. Output: file MWC$T52Res.
Q%=0:th%=0:ex%=0
ON ERROR ON ERROR OFF:PROCstop:PROCw("FAIL: error "+REPORT$+" at line "+STR$ERL):CLOSE#Q%:END
SYS "OS_GetEnv" TO e$
DIM vb% 256
SYS "OS_ReadVarVal","MWC$T52Res",vb%,255,0,3 TO ,,l%:vb%?l%=13:o$=$vb%
Q%=OPENOUT(o$)
SYS "OS_SWINumberFromString",,"XMWC_CacheOp" TO xco%
SYS "OS_SWINumberFromString",,"XMWC_ThreadExit" TO xex%
DIM code% 1024,cb% 64,cb2% 256,stk% 16384,buf% 12288,pb% 16,h%(3),big% 3*65536+4096
pg%=(buf%+4095) AND NOT 4095:cb%=(cb%+63) AND NOT 63
FOR pass%=0 TO 2 STEP 2
P%=code%
[OPT pass%
.rdu STMFD R13!,{R1-R11,R14}
MOV R8,R1
MOV R9,R2
MOV R10,R4
MOV R11,#0
SWI "OS_EnterOS"
MOV R0,#14
MOV R1,R8
SWI "OS_Memory"
MOV R7,R3
.rl LDR R3,[R2],#4
CMP R3,R10
ADDNE R11,R11,#1
SUBS R9,R9,#4
BGT rl
MOV R0,#15
MOV R1,R7
SWI "OS_Memory"
MRS R3,CPSR
BIC R3,R3,#&1F
ORR R3,R3,#&10
MSR CPSR_c,R3
MOV R0,R11
LDMFD R13!,{R1-R11,PC}
.irqoff STMFD R13!,{R14}
SWI "OS_EnterOS"
MRS R3,CPSR
ORR R3,R3,#&80
MSR CPSR_c,R3
MOV R0,#4
SWI xco%
MOVVS R12,#1
MOVVC R12,#0
MRS R3,CPSR
BIC R3,R3,#&9F
ORR R3,R3,#&10
MSR CPSR_c,R3
CMP R12,R12
MOV R0,R12
LDMFD R13!,{PC}
.th MOV R4,R0
MOV R7,#0
.tw LDR R6,[R4]
CMP R6,#0
BMI tx
CMP R6,R7
BEQ tw
MOV R7,R6
LDR R5,[R4,#4]
MOV R3,#0
.tl STR R6,[R5,R3]
ADD R3,R3,#4
CMP R3,#4096
BLT tl
MOV R3,#0
EQUD &EE073FBA
STR R6,[R4,#8]
B tw
.tx MOV R0,#0
SWI xex%
.t2 MOV R4,R0
MOV R7,#0
MOV R8,#0
.t2l LDR R6,[R4]
CMP R6,#0
BMI tx
MOV R0,#0
LDR R1,[R4,#4]
ADD R2,R1,#65536
SWI xco%
ADDVS R8,R8,#1
STRVS R8,[R4,#12]
ADD R7,R7,#1
STR R7,[R4,#8]
B t2l
]
NEXT
SYS "MWC_Info" TO ver%,nw%,,,,,,,lvl%
PROCw("MWCTest52: MWC "+STR$(ver% DIV 100)+"."+STR$(ver% MOD 100)+", level "+STR$lvl%+", "+STR$nw%+" worker cores")
pb%!0=0:pb%!4=pg%:pb%!8=0
!pg%=1
SYS "OS_Memory",&2200,pb%,1
pa%=pb%!8
ok%=TRUE
SYS "OS_ReadVarVal","MWC$Level",vb%,255,0,3 TO ,,l%:vb%?l%=13
PROCw("  MWC$Level is "+$vb%):IF VAL$vb%<>lvl% THEN ok%=FALSE:PROCw("  FAIL: MWC_Info says "+STR$lvl%)
!cb%=0:cb%!4=pg%:cb%!8=0
SYS "MWC_ThreadCreate",th,cb%,stk%+4096,0,0 TO h%(0)
th%=1
n%=0
PROCrun(100,FALSE)
PROCw("  1 whole clean alone: "+STR$bad%+" of 100 pages wrong in memory (on the i.MX6 all are: the worker's L1 is left out)")
PROCrun(1000,TRUE)
PROCw("  1 with MWC_CacheOp 4 first: "+STR$bad%+" of 1000 pages wrong, "+STR$err%+" errors")
IF bad%<>0 OR err%<>0 THEN ok%=FALSE
PROCtime("2 one worker busy")
PROCstop
PROCtime("2 all idle")
!cb2%=0
FOR i%=1 TO nw%
IF i%<4 THEN c%=cb2%+i%*32:!c%=0:c%!4=(big%+4095 AND NOT 4095)+(i%-1)*65536:c%!8=0:c%!12=0:SYS "MWC_ThreadCreate",t2,c%,stk%+i%*4096,0,0 TO h%(i%-1):th%=i%
NEXT
PROCtime("2 workers cleaning by address")
t%=TIME:k%=0
REPEAT
SYS "OS_MMUControl",&80000001
k%+=1
FOR i%=0 TO 65535 STEP 4096:big%!i%=k%:NEXT
UNTIL TIME-t%>1000
f%=0:l%=0:e%=0
FOR i%=1 TO th%
SYS "MWC_ThreadInfo",h%(i%-1) TO s%
IF s%=3 OR s%=4 OR s%=5 THEN f%+=1
l%+=cb2%!(i%*32+8):e%+=cb2%!(i%*32+12)
NEXT
PROCw("  3 10 s: "+STR$k%+" whole cleans on core 0, "+STR$l%+" 64 KB cleans on "+STR$th%+" workers: "+STR$f%+" threads stopped, "+STR$e%+" errors")
IF f%<>0 OR e%<>0 THEN ok%=FALSE
FOR i%=1 TO th%:cb2%!(i%*32)=-1:NEXT
PROCstop
IF ok% THEN PROCw("PASS") ELSE PROCw("FAIL")
CLOSE#Q%
END
DEF PROCrun(m%,op%)
LOCAL i%,t%,b%
bad%=0:err%=0
FOR i%=1 TO m%
n%+=1
!cb%=n%
t%=TIME
REPEAT:UNTIL cb%!8=n% OR TIME-t%>100
IF cb%!8<>n% THEN PROCw("  the thread didn't answer"):err%+=1
IF op% THEN SYS "XMWC_CacheOp",4 TO b%;f%:IF f% AND 1 THEN err%+=1
SYS "OS_MMUControl",&80000001
A%=0:B%=pa%:C%=4096:D%=0:E%=n%
b%=USR(rdu)
IF b%<>0 THEN bad%+=1
NEXT
ENDPROC
DEF PROCtime(a$)
LOCAL i%,c%,d%,hz%,m%,s%,e%,f%,x%
FOR i%=1 TO 1000
SYS "MWC_ReadCounter" TO c%,,hz%
SYS "XMWC_CacheOp",4 TO x%;f%
SYS "MWC_ReadCounter" TO d%
IF f% AND 1 THEN e%+=1
d%-=c%:s%+=d%:IF d%>m% THEN m%=d%
NEXT
FOR i%=1 TO 200:IF USR(irqoff)<>0 THEN e%+=1
NEXT
PROCw("  "+a$+": "+STR$INT(s%/hz%*1000+.5)+" us on average, longest "+STR$INT(m%/hz%*1000000+.5)+" us; "+STR$e%+" errors (200 with IRQs off)")
IF e%<>0 THEN ok%=FALSE
ENDPROC
DEF PROCstop
LOCAL i%,s%,t%
IF th%=0 THEN ENDPROC
!cb%=-1:t%=TIME
FOR i%=0 TO th%-1
REPEAT:SYS "XMWC_ThreadInfo",h%(i%) TO s%:UNTIL s%=3 OR s%=4 OR s%=5 OR TIME-t%>200
IF s%=5 THEN PROCw("  a thread faulted"):ok%=FALSE
SYS "XMWC_ThreadFree",h%(i%)
NEXT
SYS "XMWC_TaskExit"
th%=0
ENDPROC
DEF PROCw(a$)
IF Q%<>0 THEN BPUT#Q%,a$
ENDPROC
