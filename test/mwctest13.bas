REM MWCTest13: MWC 0.18 (level 10). MWC_Info r9 is the address of the
REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
REM "serving" word: the handle of the aux thread whose SWI core 0 is running,
REM else 0. A thread takes the word's CRC with a forwarded OS_CRC, served
REM while the word = its own handle; core 0 compares. Output: out13.
ON ERROR PROCerr : END
d$="SDFS::ePic.$.Test.MWC."
fh%=0 : ok%=TRUE : last$=""
fh%=OPENOUT(d$+"out13")
SYS "MWC_Info" TO ver%,,,,,,,,lvl%,sw%
PROCp("MWC version "+STR$ver%+", interface level "+STR$lvl%+", serving word at &"+STR$~sw%)
IF lvl%<10 THEN PROCp("(needs level 10)") : ok%=FALSE : PROCend
DIM blk% 64, stk% 4100
FOR i%=0 TO 60 STEP 4 : blk%!i%=0 : NEXT
blk%!0=sw%
PROCasm
PROCp("on core 0 the word reads &"+STR$~!sw%)
IF !sw%<>0 THEN ok%=FALSE
SYS "MWC_ThreadCreate",tr%,blk%,(stk%+4096) AND NOT 7,0,0 TO h%
t%=TIME : REPEAT : SYS "MWC_ThreadInfo",h% TO st% : UNTIL st%=3 OR st%=5 OR TIME-t%>300
SYS "MWC_ThreadInfo",h% TO st%,r%
blk%!40=h% : SYS "OS_CRC",0,blk%+40,blk%+44,1 TO c%
blk%!40=0 : SYS "OS_CRC",0,blk%+40,blk%+44,1 TO z%
PROCp("thread state "+STR$st%+"; CRC of the word while its SWI was served &"+STR$~r%+"; of its handle &"+STR$~h%+" &"+STR$~c%+" (of 0: &"+STR$~z%+")")
IF st%<>3 OR r%<>c% THEN ok%=FALSE
SYS "XMWC_ThreadFree",h%
PROCp("afterwards on core 0 &"+STR$~!sw%)
IF !sw%<>0 THEN ok%=FALSE
PROCend
END

DEF PROCasm
LOCAL pass%
DIM code% 256
FOR pass%=0 TO 2 STEP 2
P%=code%
[ OPT pass%
.tr
STMFD R13!,{R4,R14}
MOV R4,R0
MOV R0,#0
LDR R1,[R4,#0]
ADD R2,R1,#4
MOV R3,#1
SWI "XOS_CRC"
LDMFD R13!,{R4,PC}
]
NEXT
SYS "OS_SynchroniseCodeAreas",1,code%,code%+255
tr%=tr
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
PROCp(FNok(ok%)+": the serving word")
SYS "OS_SetVarVal","MWC$Test13Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
END
ENDPROC

DEF PROCerr
ok%=FALSE
PROCp("FAIL: error "+REPORT$+" at line "+STR$ERL)
SYS "OS_SetVarVal","MWC$Test13Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
ENDPROC
