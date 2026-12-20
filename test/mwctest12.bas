REM MWCTest12: MWC 0.17. A forwarded SWI's doorbell comes while core 0 is
REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
REM in SVC mode (here: OS_EnterOS and a 2 ms spin), so its callback waits;
REM then core 0 calls MWC_Core0Wait. 0.16 sleeps until the next interrupt
REM (up to a centisecond); 0.17 returns at once (r0 = 3) so the callback
REM runs. Output: out12, MWC$Test12Res. Multicore, 2026-12-03.
ON ERROR PROCerr : END
d$="SDFS::ePic.$.Test.MWC."
fh%=0 : ok%=TRUE : last$=""
fh%=OPENOUT(d$+"out12")
SYS "MWC_Info" TO ver%,,,,,,,,lvl%
PROCp("MWC version "+STR$ver%+", interface level "+STR$lvl%)
DIM blk% 64, stk% 4100
FOR i%=0 TO 60 STEP 4 : blk%!i%=0 : NEXT
blk%!28=108000 : REM 2 ms of the 54 MHz counter
PROCasm
SYS "MWC_ThreadCreate",sw%,blk%,(stk%+4096) AND NOT 7,0,0 TO h%
t%=TIME : REPEAT : UNTIL blk%!16>0 OR TIME-t%>100
sum%=0 : mx%=0 : n3%=0 : N%=30
FOR i%=1 TO N%
  A%=blk% : CALL cw%
  d%=blk%!20 : sum%+=d% : IF d%>mx% THEN mx%=d%
  IF blk%!24=3 THEN n3%+=1
  SYS "OS_ReadMonotonicTime"
NEXT
blk%!4=1 : t%=TIME : REPEAT : SYS "MWC_ThreadInfo",h% TO st% : UNTIL st%=3 OR TIME-t%>300
SYS "XMWC_ThreadFree",h%
av%=sum% DIV N% DIV 54 : mxu%=mx% DIV 54
PROCp("Core0Wait after a doorbell in SVC: average "+STR$av%+" us, longest "+STR$mxu%+" us; returned 3 (not slept) "+STR$n3%+" of "+STR$N%)
PROCp("thread state "+STR$st%+", its SWIs "+STR$(blk%!16))
IF av%>500 OR st%<>3 THEN ok%=FALSE
PROCend
END

DEF PROCasm
LOCAL pass%
DIM code% 256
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
MOV R2,#&5000
.sd
SUBS R2,R2,#1
BNE sd
LDR R1,[R4,#4]
CMP R1,#0
BEQ sl
MOV R0,#0
LDMFD R13!,{R4,PC}
.cw
STMFD R13!,{R4-R8,R14}
MOV R4,R0
SWI "OS_EnterOS"
STMFD R13!,{R14}
EQUD &F1080080
EQUD &EC510F1E
MOV R5,R0
.spin
EQUD &EC510F1E
SUB R2,R0,R5
LDR R3,[R4,#28]
CMP R2,R3
BLO spin
EQUD &EC510F1E
MOV R6,R0
ADD R0,R4,#32
MOV R1,#0
MOV R2,#0
MOV R3,#0
SWI "XMWC_Core0Wait"
MOV R7,R0
EQUD &EC510F1E
SUB R0,R0,R6
STR R0,[R4,#20]
STR R7,[R4,#24]
LDMFD R13!,{R14}
EQUD &E321F010
LDMFD R13!,{R4-R8,PC}
]
NEXT
SYS "OS_SynchroniseCodeAreas",1,code%,code%+255
sw%=sw : cw%=cw
ENDPROC

DEF PROCp(r$)
PRINT r$
IF fh% THEN BPUT#fh%,r$
last$=r$
ENDPROC

DEF FNok(o%)
IF o% THEN ="pass"
="FAIL"

DEF PROCend
PROCp(FNok(ok%)+": Core0Wait doesn't sleep past a pending callback")
SYS "OS_SetVarVal","MWC$Test12Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
END
ENDPROC

DEF PROCerr
ok%=FALSE
PROCp("FAIL: error "+REPORT$+" at line "+STR$ERL)
SYS "OS_SetVarVal","MWC$Test12Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
ENDPROC
