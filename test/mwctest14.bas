REM MWCTest14: MWC 0.19. Core 0 makes V3DRender's marked OS_UpCall 6 (r2 =
REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
REM "V3DR") while a worker thread forwards SWIs; MWC serves them inside it
REM until the poll word is set (by the thread, after 300 more) or 2 cs pass.
REM Unmarked, nothing is served inside. Not in a TaskWindow (it claims UpCall
REM 6 too, and would wait for the word for ever). Output: out14, MWC$Test14Res.
ON ERROR PROCerr : END
d$="SDFS::ePic.$.Test.MWC."
fh%=0 : ok%=TRUE : last$=""
fh%=OPENOUT(d$+"out14")
SYS "MWC_Info" TO ver%,,,,,,,,lvl%
PROCp("MWC version "+STR$ver%+", interface level "+STR$lvl%)
DIM blk% 64, stk% 4100, pw% 8
FOR i%=0 TO 60 STEP 4 : blk%!i%=0 : NEXT
blk%!24=pw% : blk%!20=-1 : !pw%=0
PROCasm
SYS "MWC_ThreadCreate",sw%,blk%,(stk%+4096) AND NOT 7,0,0 TO h%
t%=TIME : REPEAT : UNTIL blk%!16>0 OR TIME-t%>100
REM (1) marked: served inside until the thread sets the word
!pw%=0 : c0%=blk%!16 : blk%!20=c0%+300
SYS "OS_ReadMonotonicTime" TO t0%
SYS "OS_UpCall",6,pw%,&52443356,0
SYS "OS_ReadMonotonicTime" TO t1%
c1%=blk%!16
PROCp("marked: inside the UpCall "+STR$(t1%-t0%)+" cs, the thread's SWIs served meanwhile "+STR$(c1%-c0%)+", poll word "+STR$!pw%)
IF !pw%=0 OR c1%-c0%<300 THEN ok%=FALSE
REM (2) marked, the word never set: back after about 2 cs
blk%!20=-1 : !pw%=0 : c0%=blk%!16
SYS "OS_ReadMonotonicTime" TO t0%
SYS "OS_UpCall",6,pw%,&52443356,0
SYS "OS_ReadMonotonicTime" TO t1%
c1%=blk%!16
PROCp("marked, word never set: "+STR$(t1%-t0%)+" cs, SWIs served meanwhile "+STR$(c1%-c0%))
IF t1%-t0%>5 OR c1%-c0%<10 THEN ok%=FALSE
REM (3) unmarked: passed straight on
!pw%=0 : c0%=blk%!16
SYS "OS_UpCall",6,pw%,0,0
c1%=blk%!16
PROCp("unmarked: SWIs served meanwhile "+STR$(c1%-c0%))
IF c1%-c0%>2 THEN ok%=FALSE
blk%!4=1 : t%=TIME : REPEAT : SYS "MWC_ThreadInfo",h% TO st% : UNTIL st%=3 OR TIME-t%>300
SYS "XMWC_ThreadFree",h%
PROCp("thread state "+STR$st%)
IF st%<>3 THEN ok%=FALSE
OSCLI "MWCInfo { > "+d$+"info14 }"
f%=OPENIN(d$+"info14")
WHILE NOT EOF#f%
  l$=GET$#f% : n%=INSTR(l$,"V3DRender GPU waits") : IF n% THEN PROCp("MWCInfo: "+MID$(l$,n%))
ENDWHILE
CLOSE#f%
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
LDR R2,[R4,#20]
CMP R1,R2
LDREQ R3,[R4,#24]
MOVEQ R2,#1
STREQ R2,[R3]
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
PROCp(FNok(ok%)+": forwarded SWIs served inside V3DRender's marked UpCall 6")
SYS "OS_SetVarVal","MWC$Test14Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
END
ENDPROC

DEF PROCerr
ok%=FALSE
PROCp("FAIL: error "+REPORT$+" at line "+STR$ERL)
SYS "OS_SetVarVal","MWC$Test14Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
ENDPROC
