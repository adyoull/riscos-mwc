REM MWCTest8: MWC 0.12 (interface level 8) bounds the serving of forwarded
REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
REM SWIs: a thread making SWIs nonstop must not stop core 0's own code.
REM Output: SDFS::ePic.$.Test.MWC.out8, MWC$Test8Res. Multicore, 2026-12-02.
ON ERROR PROCerr : END
d$="SDFS::ePic.$.Test.MWC."
fh%=0 : ok%=TRUE : last$=""
fh%=OPENOUT(d$+"out8")
SYS "MWC_Info" TO ver%,,,,,,,,lvl%
PROCp("MWC version "+STR$ver%+", interface level "+STR$lvl%)
DIM blk% 64, stk% 4100
FOR i%=0 TO 60 STEP 4 : blk%!i%=0 : NEXT
PROCasm
p0%=FNpaused
n0%=FNspin(50)
PROCp("core 0 alone: "+STR$n0%+" loops in 0.5 s")
SYS "MWC_ThreadCreate",swier%,blk%,(stk%+4096) AND NOT 7,0,0 TO h%
t%=TIME : REPEAT : UNTIL blk%!16>0 OR TIME-t%>100
a%=blk%!16 : n1%=FNspin(50) : s1%=blk%!16-a%
PROCp("with a thread making SWIs nonstop: "+STR$n1%+" loops in 0.5 s ("+STR$(n1%*100 DIV (n0%+1))+"%); its SWIs then "+STR$s1%)
blk%!4=1 : t%=TIME : REPEAT : SYS "MWC_ThreadInfo",h% TO st% : UNTIL st%=3 OR TIME-t%>500
SYS "MWC_ThreadInfo",h% TO st%
SYS "XMWC_ThreadFree",h%
p1%=FNpaused
PROCp("thread state "+STR$st%+"; SWIs in all "+STR$(blk%!16)+"; serving paused at the limit "+STR$(p1%-p0%)+" times")
IF lvl%<8 THEN PROCp("(no limit before level 8)")
IF n1%*4<n0% OR s1%<1000 OR p1%<=p0% OR st%<>3 THEN ok%=FALSE
PROCend
END

DEF FNspin(cs%)
LOCAL t%,n%
t%=TIME : REPEAT n%+=1 : UNTIL TIME-t%>=cs%
=n%

DEF FNpaused
LOCAL f%,l$,i%,v%
OSCLI "MWCInfo { > "+d$+"info8 }"
f%=OPENIN(d$+"info8")
WHILE NOT EOF#f%
  l$=GET$#f% : i%=INSTR(l$,"serving paused at the limit ")
  IF i% THEN v%=VAL(MID$(l$,i%+28))
ENDWHILE
CLOSE#f%
=v%

DEF PROCasm
LOCAL pass%
DIM code% 128
FOR pass%=0 TO 2 STEP 2
P%=code%
[ OPT pass%
.swier
STMFD R13!,{R4,R14}
MOV R4,R0
.sloop
SWI "XOS_ReadMonotonicTime"
LDR R1,[R4,#16]
ADD R1,R1,#1
STR R1,[R4,#16]
CMP R1,#&200000
BHS send
LDR R1,[R4,#4]
CMP R1,#0
BEQ sloop
.send
MOV R0,#77
LDMFD R13!,{R4,PC}
]
NEXT
SYS "OS_SynchroniseCodeAreas",1,code%,code%+127
swier%=swier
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
PROCp(FNok(ok%)+": serving bounded")
SYS "OS_SetVarVal","MWC$Test8Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
END
ENDPROC

DEF PROCerr
ok%=FALSE
PROCp("FAIL: error "+REPORT$+" at line "+STR$ERL)
blk%!4=1
SYS "OS_SetVarVal","MWC$Test8Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
ENDPROC
