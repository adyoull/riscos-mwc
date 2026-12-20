REM MWCTest20: MWC 0.38. OS_SynchroniseCodeAreas from an aux thread is done
REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
REM on the worker: a thread rewrites one instruction (MOV R0,#n) in a buffer,
REM syncs (range form, then whole form, alternately), calls it and checks n.
REM V is set before each SWI and must come back clear (also XMWC_Yield).
REM Output: out20, MWC$Test20Res.
ON ERROR PROCerr : END
d$="SDFS::ePic.$.Test.MWC."
fh%=0 : ok%=TRUE : last$=""
fh%=OPENOUT(d$+"out20")
SYS "MWC_Info" TO ver%,,,,,,,,lvl%
PROCp("MWC version "+STR$ver%+", interface level "+STR$lvl%)
SYS "OS_SWINumberFromString",,"XMWC_Yield" TO yld%
DIM blk% 64, stk% 8200, jit% 64
FOR i%=0 TO 60 STEP 4 : blk%!i%=0 : NEXT
jit%=(jit%+15) AND NOT 15
!jit%=&E3A00000 : jit%!4=&E1A0F00E
blk%!20=jit% : blk%!40=&E1A0F00E
PROCasm
SYS "MWC_ThreadCreate",tw%,blk%,(stk%+8192) AND NOT 7,0,0 TO h%
t%=TIME : REPEAT : UNTIL TIME-t%>300
blk%!4=1
t%=TIME : REPEAT : SYS "MWC_ThreadInfo",h% TO st% : UNTIL st%=3 OR TIME-t%>300
IF st%<>3 THEN ok%=FALSE : PROCp("thread state "+STR$st%)
SYS "XMWC_ThreadFree",h%
n%=blk%!16
PROCp("syncs in 3 s: "+STR$n%+" ("+STR$(n% DIV 3)+" a second)")
PROCp("wrong code run: "+STR$blk%!28)
PROCp("V set after OS_SynchroniseCodeAreas: "+STR$blk%!24)
PROCp("registers not kept: "+STR$blk%!36)
PROCp("V set after XMWC_Yield: "+STR$blk%!32)
IF n%<1000 OR blk%!28<>0 OR blk%!24<>0 OR blk%!36<>0 OR blk%!32<>0 THEN ok%=FALSE
PROCend
END

DEF PROCasm
LOCAL pass%
DIM code% 512
FOR pass%=0 TO 2 STEP 2
P%=code%
[ OPT pass%
.tw
STMFD R13!,{R4-R9,R14}
MOV R4,R0
.tl
LDR R5,[R4,#16]
AND R6,R5,#255
ORR R6,R6,#&E3000000
ORR R6,R6,#&00A00000
LDR R7,[R4,#20]
STR R6,[R7]
LDR R8,[R4,#40]
STR R8,[R7,#4]
TST R5,#1
MOVEQ R0,#1
MOVNE R0,#0
MOV R1,R7
ADD R2,R7,#7
MOV R9,#&80000000
CMP R9,#1
SWI &2006E
LDRVS R9,[R4,#24]
ADDVS R9,R9,#1
STRVS R9,[R4,#24]
CMP R1,R7
LDRNE R9,[R4,#36]
ADDNE R9,R9,#1
STRNE R9,[R4,#36]
MOV R14,PC
MOV PC,R7
AND R1,R5,#255
CMP R0,R1
LDRNE R9,[R4,#28]
ADDNE R9,R9,#1
STRNE R9,[R4,#28]
TST R5,#255
BNE ty
MOV R9,#&80000000
CMP R9,#1
SWI yld%
LDRVS R9,[R4,#32]
ADDVS R9,R9,#1
STRVS R9,[R4,#32]
.ty
ADD R5,R5,#1
STR R5,[R4,#16]
LDR R1,[R4,#4]
CMP R1,#0
BEQ tl
MOV R0,#0
LDMFD R13!,{R4-R9,PC}
]
NEXT
SYS "OS_SynchroniseCodeAreas",1,code%,code%+511
tw%=tw
ENDPROC

DEF PROCp(r$)
PRINT r$
IF fh% THEN BPUT#fh%,r$
last$=r$
ENDPROC

DEF PROCend
IF ok% THEN PROCp("pass: code synchronised on the worker") ELSE PROCp("FAIL")
SYS "OS_SetVarVal","MWC$Test20Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
END
ENDPROC

DEF PROCerr
ok%=FALSE
PROCp("FAIL: error "+REPORT$+" at line "+STR$ERL)
SYS "OS_SetVarVal","MWC$Test20Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
ENDPROC
