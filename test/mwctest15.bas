REM MWCTest15: MWC 0.20. Inside V3DRender's marked UpCall 6, MWC serves
REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
REM forwarded SWIs but not GPU waits that could block (V3DRender_Ioctl
REM SYNCOBJ_WAIT or WAIT_BO with a timeout): those wait for the callback.
REM A thread makes such ioctls on a bad file (V3DRender answers at once).
REM Not in a TaskWindow. Output: out15, MWC$Test15Res.
ON ERROR PROCerr : END
d$="SDFS::ePic.$.Test.MWC."
fh%=0 : ok%=TRUE : last$=""
fh%=OPENOUT(d$+"out15")
SYS "MWC_Info" TO ver%,,,,,,,,lvl%
PROCp("MWC version "+STR$ver%+", interface level "+STR$lvl%)
DIM blk% 64, stk% 4100, pw% 8, arg% 64
FOR i%=0 TO 60 STEP 4 : blk%!i%=0 : arg%!i%=0 : NEXT
blk%!24=arg%
PROCasm
REM (1) SYNCOBJ_WAIT with a timeout: not served inside the UpCall
blk%!28=&C02864C3 : arg%!8=12345 : arg%!12=0
h%=FNmake : c0%=blk%!16 : !pw%=0
SYS "OS_UpCall",6,pw%,&52443356,0
c1%=blk%!16
SYS "OS_ReadMonotonicTime" : c2%=blk%!16
PROCp("SYNCOBJ_WAIT with a timeout: served inside the UpCall "+STR$(c1%-c0%)+", then "+STR$(c2%-c1%)+" more by the callback; result "+STR$blk%!32)
IF c1%-c0%>1 THEN ok%=FALSE
PROCstop(h%)
REM (2) the same with timeout 0 (a busy check): served inside
arg%!8=0 : arg%!12=0
h%=FNmake : c0%=blk%!16 : !pw%=0
SYS "OS_UpCall",6,pw%,&52443356,0
c1%=blk%!16
PROCp("SYNCOBJ_WAIT, timeout 0: served inside the UpCall "+STR$(c1%-c0%))
IF c1%-c0%<100 THEN ok%=FALSE
PROCstop(h%)
REM (3) WAIT_BO with a timeout: not served inside
blk%!28=&C0106441 : arg%!8=1000000
h%=FNmake : c0%=blk%!16 : !pw%=0
SYS "OS_UpCall",6,pw%,&52443356,0
c1%=blk%!16
PROCp("WAIT_BO with a timeout: served inside the UpCall "+STR$(c1%-c0%))
IF c1%-c0%>1 THEN ok%=FALSE
PROCstop(h%)
OSCLI "MWCInfo { > "+d$+"info15 }"
f%=OPENIN(d$+"info15")
WHILE NOT EOF#f%
  l$=GET$#f% : n%=INSTR(l$,"V3DRender GPU waits") : IF n% THEN PROCp("MWCInfo: "+MID$(l$,n%))
ENDWHILE
CLOSE#f%
PROCend
END

DEF FNmake
LOCAL h%,t%
blk%!4=0 : blk%!16=0
SYS "MWC_ThreadCreate",sw%,blk%,(stk%+4096) AND NOT 7,0,0 TO h%
t%=TIME : REPEAT : UNTIL blk%!16>2 OR TIME-t%>100
=h%

DEF PROCstop(h%)
LOCAL t%,st%
blk%!4=1 : t%=TIME : REPEAT : SYS "MWC_ThreadInfo",h% TO st% : UNTIL st%=3 OR TIME-t%>300
IF st%<>3 THEN ok%=FALSE : PROCp("thread state "+STR$st%)
SYS "XMWC_ThreadFree",h%
ENDPROC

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
MVN R0,#0
LDR R1,[R4,#28]
LDR R2,[R4,#24]
SWI &7AFC3
STR R0,[R4,#32]
LDR R1,[R4,#16]
ADD R1,R1,#1
STR R1,[R4,#16]
MOV R2,#&4000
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
sw%=sw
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
PROCp(FNok(ok%)+": GPU waits not served inside another GPU wait")
SYS "OS_SetVarVal","MWC$Test15Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
END
ENDPROC

DEF PROCerr
ok%=FALSE
PROCp("FAIL: error "+REPORT$+" at line "+STR$ERL)
SYS "OS_SetVarVal","MWC$Test15Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
ENDPROC
