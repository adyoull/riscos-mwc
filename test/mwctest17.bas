REM MWCTest17: MWC 0.22. A program makes a thread before Wimp_Initialise
REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
REM (as 0 A.D. does), then becomes a Wimp task: !Cores and *MWCInfo should
REM name the task, not "(not a Wimp task)". Runs 6 s. Not in a TaskWindow.
DIM blk% 64, stk% 4100, code% 256, b% 256
FOR i%=0 TO 60 STEP 4 : blk%!i%=0 : NEXT
FOR pass%=0 TO 2 STEP 2
P%=code%
[ OPT pass%
.sw
STMFD R13!,{R4,R14}
MOV R4,R0
.sl
SWI "XOS_ReadMonotonicTime"
LDR R1,[R4,#16]
ADD R1,R1,#1
STR R1,[R4,#16]
MOV R2,#&100000
.sd
SUBS R2,R2,#1
BNE sd
LDR R1,[R4,#4]
CMP R1,#0
BEQ sl
MOV R0,#0
LDMFD R13!,{R4,PC}
]
NEXT
SYS "OS_SynchroniseCodeAreas",1,code%,code%+255
SYS "MWC_ThreadCreate",sw,blk%,(stk%+4096) AND NOT 7,0,0 TO h%
SYS "Wimp_Initialise",310,&4B534154,"MWCTest17" TO ,t%
T%=TIME
REPEAT : SYS "Wimp_Poll",0,b% : UNTIL TIME-T%>600
blk%!4=1 : T%=TIME : REPEAT : SYS "MWC_ThreadInfo",h% TO st% : UNTIL st%=3 OR TIME-T%>300
SYS "XMWC_ThreadFree",h%
SYS "Wimp_CloseDown",t%,&4B534154
