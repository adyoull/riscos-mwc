REM MWCTest5: MWC 0.09 (interface level 7) MWC_SetForwardWord.
REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
REM Output: SDFS::ePic.$.Test.MWC.out5, MWC$Test5Res. Multicore, 2026-12-02.
ON ERROR PROCerr : END
d$="SDFS::ePic.$.Test.MWC."
fh%=0 : ok%=TRUE : last$="" : rw%=0
fh%=OPENOUT(d$+"out5")
SYS "MWC_Info" TO ver%,nw%,fr%,,,,,,lvl%
PROCp("MWC version "+STR$ver%+", interface level "+STR$lvl%)
IF lvl%<7 THEN PROCp("FAIL: needs level 7") : ok%=FALSE : PROCend
DIM blk% 64, stk% 16400, app% 8
FOR i%=0 TO 60 STEP 4 : blk%!i%=0 : NEXT
SYS "OS_Module",6,,,16 TO ,,rw%
!rw%=0
PROCasm
SYS "XMWC_SetForwardWord",app% TO e% ;f%
IF (f% AND 1)=0 THEN ok%=FALSE : PROCp("a word in application space: no error") ELSE PROCp("a word in application space: error &"+STR$~(!e%)+" "+FNstr(e%+4)) : IF !e%<>&81A519 THEN ok%=FALSE
SYS "MWC_SetForwardWord",rw%
h%=FNmake(swier%)
n%=0 : set%=0
FOR k%=1 TO 20
  t%=TIME : REPEAT : UNTIL !rw%<>0 OR TIME-t%>50
  IF !rw%<>0 THEN set%+=1
  !rw%=0
NEXT
PROCp("a thread making SWIs: the word was set "+STR$set%+" times in 20 looks; SWIs made "+STR$(blk%!16))
IF set%<18 THEN ok%=FALSE
blk%!4=1 : t%=TIME : REPEAT : SYS "MWC_ThreadInfo",h% TO st% : UNTIL st%=3 OR TIME-t%>100
SYS "XMWC_ThreadFree",h%
!rw%=0 : PROCwait(20)
PROCp("no threads: the word stays "+STR$(!rw%))
IF !rw%<>0 THEN ok%=FALSE
SYS "MWC_SetForwardWord",0
blk%!4=0 : blk%!16=0 : h%=FNmake(swier%) : PROCwait(20)
PROCp("word cleared (0): word "+STR$(!rw%)+" while "+STR$(blk%!16)+" SWIs were made")
IF !rw%<>0 OR blk%!16=0 THEN ok%=FALSE
blk%!4=1 : t%=TIME : REPEAT : SYS "MWC_ThreadInfo",h% TO st% : UNTIL st%=3 OR TIME-t%>100
SYS "XMWC_ThreadFree",h%
PROCend
END

DEF FNmake(e%)
LOCAL h%
SYS "MWC_ThreadCreate",e%,blk%,(stk%+16384) AND NOT 7,0,0 TO h%
=h%

DEF PROCwait(cs%)
LOCAL t%
t%=TIME : REPEAT : UNTIL TIME-t%>=cs%
ENDPROC

DEF PROCasm
LOCAL pass%
DIM code% 256
FOR pass%=0 TO 2 STEP 2
P%=code%
[ OPT pass%
.swier
STMFD R13!,{R4,R14}
MOV R4,R0
.sloop
MOV R2,#&8000
.sdly
SUBS R2,R2,#1
BNE sdly
SWI "XOS_ReadMonotonicTime"
LDR R1,[R4,#16]
ADD R1,R1,#1
STR R1,[R4,#16]
LDR R1,[R4,#4]
CMP R1,#0
BEQ sloop
MOV R0,#77
LDMFD R13!,{R4,PC}
]
NEXT
SYS "OS_SynchroniseCodeAreas",1,code%,code%+255
swier%=swier
ENDPROC

DEF FNstr(a%)
LOCAL s$
WHILE ?a%>=32 : s$+=CHR$?a% : a%+=1 : ENDWHILE
=s$

DEF PROCp(r$)
PRINT r$
IF fh% THEN BPUT#fh%,r$
last$=r$
ENDPROC

DEF FNok(o%)
IF o% THEN ="pass"
="FAIL"

DEF PROCend
SYS "XMWC_SetForwardWord",0
IF rw% THEN SYS "XOS_Module",7,,rw% : rw%=0
PROCp(FNok(ok%)+": forward word")
SYS "OS_SetVarVal","MWC$Test5Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
END
ENDPROC

DEF PROCerr
ok%=FALSE
PROCp("FAIL: error "+REPORT$+" at line "+STR$ERL)
SYS "XMWC_SetForwardWord",0
IF rw% THEN SYS "XOS_Module",7,,rw% : rw%=0
SYS "OS_SetVarVal","MWC$Test5Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
ENDPROC
