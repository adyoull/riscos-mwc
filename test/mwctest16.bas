REM MWCTest16: MWC 0.21. Inside V3DRender's marked UpCall 6, a forwarded
REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
REM SYNCOBJ_WAIT with a timeout is first tried with timeout 0: if done it is
REM served there; if not (-ETIME) it waits, as it was, for the callback.
REM Uses a real V3DRender file and sync object (no GPU work). Not in a
REM TaskWindow. MWC$Test16Phases: 0, 1 or 01 (default 1: signalled only).
REM The thread makes at most 40 waits. Output: out16, MWC$Test16Res.
ON ERROR PROCerr : END
d$="SDFS::ePic.$.Test.MWC."
fh%=0 : ok%=TRUE : last$="" : fd%=0 : da%=0
fh%=OPENOUT(d$+"out16")
SYS "MWC_Info" TO ver%,,,,,,,,lvl%
PROCp("MWC version "+STR$ver%+", interface level "+STR$lvl%)
DIM vb% 64, blk% 64, stk% 4100, pw% 8, w% 40, c% 8, hw% 8
FOR i%=0 TO 60 STEP 4 : blk%!i%=0 : NEXT
SYS "V3DRender_Open",0 TO fd%
PROCasm
blk%!24=fd% : blk%!28=w% : blk%!36=10000000
ph$="1" : SYS "XOS_ReadVarVal","MWC$Test16Phases",vb%,60,0,0 TO ,,n% : IF n%>0 THEN vb%?n%=13 : ph$=$vb%
SYS "OS_DynamicArea",0,-1,4096,-1,&80,4096,0,-1,"MWCTest16" TO ,da%,,dab%
wbase%=w%
FOR phase%=0 TO 3
IF INSTR(ph$,STR$phase%)>0 THEN
  IF phase%=3 THEN w%=dab% ELSE w%=wbase%
  blk%!28=w%
  c%!0=0 : c%!4=-(phase%=1 OR phase%=3) : REM flags: 1 = made signalled; phase 3: the structure in a dynamic area
  IF phase%=2 THEN blk%!44=0 ELSE blk%!44=3 : REM phase 2: the deadline is now (no real waiting)
  SYS "V3DRender_Ioctl",fd%,&C00864BF,c% TO r%
  hw%!0=c%!0 : hw%!4=0
  w%!0=hw% : w%!4=0 : w%!16=1 : w%!20=2 : w%!24=0 : w%!28=0
  PROCinfo : d0%=done% : n0%=notdone% : s0%=inside%
  blk%!4=0 : blk%!16=0 : IF phase%=0 THEN blk%!40=40 ELSE blk%!40=1000000
  SYS "MWC_ThreadCreate",sw%,blk%,(stk%+4096) AND NOT 7,0,0 TO h%
  t%=TIME : REPEAT : UNTIL blk%!16>0 OR TIME-t%>100
  !pw%=0
  SYS "OS_UpCall",6,pw%,&52443356,0
  SYS "OS_UpCall",6,pw%,&52443356,0
  PROCinfo
  IF phase%=0 OR phase%=2 THEN
    PROCp("not signalled (deadline +"+STR$blk%!44+" cs): probes done "+STR$(done%-d0%)+", not done "+STR$(notdone%-n0%)+"; served inside "+STR$(inside%-s0%))
    IF phase%=2 AND (notdone%-n0%<1 OR done%-d0%>0) THEN ok%=FALSE
  ELSE
    IF phase%=3 THEN p$="signalled, structure in a dynamic area" ELSE p$="signalled"
    PROCp(p$+": probes done "+STR$(done%-d0%)+", not done "+STR$(notdone%-n0%)+"; served inside "+STR$(inside%-s0%))
    IF done%-d0%<5 OR notdone%-n0%>0 THEN ok%=FALSE
  ENDIF
  blk%!4=1 : t%=TIME : REPEAT : SYS "MWC_ThreadInfo",h% TO st% : UNTIL st%=3 OR TIME-t%>300
  PROCp("  thread state "+STR$st%+", its waits "+STR$blk%!16+", last result "+STR$blk%!32)
  IF st%<>3 THEN ok%=FALSE
  IF (phase%=0 OR phase%=2) AND blk%!32<>-62 THEN ok%=FALSE
  IF (phase%=1 OR phase%=3) AND blk%!32<>0 THEN ok%=FALSE
  SYS "XMWC_ThreadFree",h%
ENDIF
NEXT
SYS "V3DRender_Close",fd% : fd%=0
SYS "OS_DynamicArea",1,da%
PROCend
END

DEF PROCinfo
LOCAL f%,l$,n%
done%=0 : notdone%=0 : inside%=0
OSCLI "MWCInfo { > "+d$+"info16 }"
f%=OPENIN(d$+"info16")
WHILE NOT EOF#f%
  l$=GET$#f%
  n%=INSTR(l$,"SWIs served inside them ") : IF n% THEN inside%=VAL(MID$(l$,n%+24))
  n%=INSTR(l$,"probed: done ") : IF n% THEN done%=VAL(MID$(l$,n%+13))
  n%=INSTR(l$,", not done ") : IF n% THEN notdone%=VAL(MID$(l$,n%+11))
ENDWHILE
CLOSE#f%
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
SWI "XOS_ReadMonotonicTime"
LDR R1,[R4,#44]
ADD R0,R0,R1
LDR R1,[R4,#36]
UMULL R2,R3,R0,R1
LDR R1,[R4,#28]
STR R2,[R1,#8]
STR R3,[R1,#12]
LDR R0,[R4,#24]
LDR R1,c3
LDR R2,[R4,#28]
SWI &7AFC3
STR R0,[R4,#32]
LDR R1,[R4,#16]
ADD R1,R1,#1
STR R1,[R4,#16]
LDR R2,[R4,#40]
CMP R1,R2
BHS sx
LDR R1,[R4,#4]
CMP R1,#0
BEQ sl
.sx
MOV R0,#0
LDMFD R13!,{R4,PC}
.c3
EQUD &C02064C3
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
PROCp(FNok(ok%)+": GPU waits probed inside V3DRender's marked UpCall 6")
SYS "OS_SetVarVal","MWC$Test16Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
END
ENDPROC

DEF PROCerr
ok%=FALSE
PROCp("FAIL: error "+REPORT$+" at line "+STR$ERL)
IF fd% THEN SYS "XV3DRender_Close",fd%
IF da% THEN SYS "XOS_DynamicArea",1,da%
SYS "OS_SetVarVal","MWC$Test16Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
ENDPROC
