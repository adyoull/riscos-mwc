REM MWCTest6: MWC 0.10 keeps the last thread faults after their threads
REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
REM (and tasks) have gone, and *MWCInfo shows them and core 0's task.
REM Output: SDFS::ePic.$.Test.MWC.out6, MWC$Test6Res. Multicore, 2026-12-02.
ON ERROR PROCerr : END
d$="SDFS::ePic.$.Test.MWC."
fh%=0 : ok%=TRUE : last$=""
fh%=OPENOUT(d$+"out6")
SYS "MWC_Info" TO ver%,nw%,fr%,,,,,,lvl%
PROCp("MWC version "+STR$ver%+", interface level "+STR$lvl%)
IF ver%<10 THEN PROCp("FAIL: needs MWC 0.10") : ok%=FALSE : PROCend
DIM blk% 64, stk% 2*16400
FOR i%=0 TO 60 STEP 4 : blk%!i%=0 : NEXT
PROCasm
h1%=FNmake(undef%,0) : PROCwait(10)
h2%=FNmake(abt%,1) : PROCwait(10)
SYS "MWC_ThreadInfo",h1% TO s1%,,k1%,,,p1%
SYS "MWC_ThreadInfo",h2% TO s2%,,k2%,,a2%,p2%
PROCp("undefined: state "+STR$s1%+" kind "+STR$k1%+" pc &"+STR$~p1%+" (code &"+STR$~ud%+")")
PROCp("abort: state "+STR$s2%+" kind "+STR$k2%+" pc &"+STR$~p2%+" address &"+STR$~a2%+" (code &"+STR$~ld%+")")
IF s1%<>5 OR s2%<>5 OR k1%<>1 OR k2%<>4 OR p1%<>ud% OR p2%<>ld% OR a2%<>&1F0010 THEN ok%=FALSE
SYS "MWC_ThreadFree",h1%
SYS "MWC_ThreadFree",h2%
OSCLI "MWCInfo { > "+d$+"info6 }"
f%=OPENIN(d$+"info6") : n%=0 : g1%=FALSE : g2%=FALSE : c0%=FALSE
WHILE NOT EOF#f%
  l$=GET$#f%
  IF INSTR(l$,"thread fault: ") THEN PROCp(l$) : n%+=1
  IF INSTR(l$,"thread fault: &"+FNh(h1%)) AND INSTR(l$,"undefined instruction at pc &"+FNh(ud%)) AND INSTR(l$,"lr &"+FNh(lrv%)) THEN g1%=TRUE
  IF INSTR(l$,"thread fault: &"+FNh(h2%)) AND INSTR(l$,"data abort at pc &"+FNh(ld%)) AND INSTR(l$,"address &001F0010") THEN g2%=TRUE
  IF INSTR(l$,"  core 0: ") THEN PROCp(l$) : c0%=TRUE
ENDWHILE
CLOSE#f%
PROCp("after ThreadFree, *MWCInfo shows "+STR$n%+" faults; the undefined one: "+STR$g1%+"; the abort: "+STR$g2%+"; core 0 line: "+STR$c0%)
IF NOT(g1% AND g2% AND c0%) THEN ok%=FALSE
PROCend
END

DEF FNh(v%)
LOCAL s$
s$=STR$~v%
=STRING$(8-LEN s$,"0")+s$

DEF FNmake(e%,k%)
LOCAL h%
SYS "MWC_ThreadCreate",e%,blk%,(stk%+(k%+1)*16400-16) AND NOT 7,0,0 TO h%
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
.undef
MOV R14,#&1200
ORR R14,R14,#&34
.ud
EQUD &E7F000F0
MOV PC,R14
.abt
MOV R1,#&1F0000
.ld
LDR R0,[R1,#16]
MOV PC,R14
]
NEXT
SYS "OS_SynchroniseCodeAreas",1,code%,code%+255
undef%=undef : abt%=abt : ud%=ud : ld%=ld : lrv%=&1234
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
PROCp(FNok(ok%)+": fault log")
SYS "OS_SetVarVal","MWC$Test6Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
END
ENDPROC

DEF PROCerr
ok%=FALSE
PROCp("FAIL: error "+REPORT$+" at line "+STR$ERL)
SYS "OS_SetVarVal","MWC$Test6Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
ENDPROC
