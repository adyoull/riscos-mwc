REM MWCTest11: MWC 0.15. A worker thread uses memory the task's slot gained
REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
REM after its table was captured: (A) the thread grows the slot itself with
REM Wimp_SlotSize, as UnixLib's malloc does, then writes there; (B) core 0
REM grows it while the thread runs, then the thread writes there; (C) a write
REM far past the slot still faults, once retried; (D) MWC_CurrentCore.
REM 0.14 faults in A (and maybe B). Output: out11, MWC$Test11Res.
REM Multicore, 2026-12-03.
ON ERROR PROCerr : END
d$="SDFS::ePic.$.Test.MWC."
fh%=0 : ok%=TRUE : last$="" : hs%=0
fh%=OPENOUT(d$+"out11")
SYS "MWC_Info" TO ver%,nw%,,,,,,,lvl%
PROCp("MWC version "+STR$ver%+", interface level "+STR$lvl%+", "+STR$nw%+" workers")
SYS "Wimp_SlotSize",-1,-1 TO slot0%
PROCp("slot at the start "+STR$(slot0% DIV 1024)+"K")
DIM blk% 64, stk% 4*16400
FOR i%=0 TO 60 STEP 4 : blk%!i%=0 : NEXT
PROCasm
REM (D) where am I?
IF ver%>=15 THEN
  SYS "MWC_CurrentCore" TO c%,t%
  PROCp("D: core 0 asks: core "+STR$c%+", thread "+STR$t%)
  h%=FNmake(td%,3) : st%=FNwait(h%) : SYS "MWC_ThreadInfo",h% TO st%,r%
  PROCp("D: a thread asks: state "+STR$st%+", core "+STR$(r% AND 15)+", handle given: "+STR$((r% AND 16)<>0))
  IF c%<>0 OR t%<>0 OR st%<>3 OR (r% AND 15)<1 OR (r% AND 15)>nw% OR (r% AND 16)=0 THEN ok%=FALSE
  SYS "MWC_ThreadFree",h%
ENDIF
REM (A) the thread grows the slot, then writes into the new part
blk%!0=1600*1024 : blk%!4=&8000+1500*1024 : blk%!8=&5A5A0001
ha%=FNmake(ta%,0) : sa%=FNwait(ha%)
SYS "MWC_ThreadInfo",ha% TO sa%,ra%,ka%,fa%,aa%,pa%
SYS "Wimp_SlotSize",-1,-1 TO slot%
IF sa%=3 THEN PROCp("A: finished, read back &"+STR$~ra%+"; slot now "+STR$(slot% DIV 1024)+"K") ELSE PROCp("A: state "+STR$sa%+", kind "+STR$ka%+", FSR &"+STR$~fa%+", address &"+STR$~aa%+", pc &"+STR$~pa%+"; slot now "+STR$(slot% DIV 1024)+"K")
IF sa%<>3 OR ra%<>&5A5A0001 THEN ok%=FALSE
REM (B) core 0 grows the slot while the thread waits, then it writes there
blk%!12=0 : blk%!16=&8000+2100*1024 : blk%!20=&5A5A0002
hb%=FNmake(tb%,1) : PROCdelay(20)
SYS "MWC_ThreadInfo",hb% TO sb%
PROCp("B: thread state "+STR$sb%+" before core 0 grows the slot")
SYS "Wimp_SlotSize",2200*1024,-1 TO slot%
blk%!12=1
sb%=FNwait(hb%)
SYS "MWC_ThreadInfo",hb% TO sb%,rb%,kb%,fb%,ab%,pb%
IF sb%=3 THEN PROCp("B: finished, read back &"+STR$~rb%+"; slot "+STR$(slot% DIV 1024)+"K") ELSE PROCp("B: state "+STR$sb%+", kind "+STR$kb%+", FSR &"+STR$~fb%+", address &"+STR$~ab%+", pc &"+STR$~pb%)
IF sb%<>3 OR rb%<>&5A5A0002 THEN ok%=FALSE
REM (C) far past the slot: still a fault, at the same place
blk%!24=&8000+30*1024*1024
hc%=FNmake(tc%,2) : sc%=FNwait(hc%)
SYS "MWC_ThreadInfo",hc% TO sc%,,kc%,fc%,ac%,pc%
PROCp("C: state "+STR$sc%+", kind "+STR$kc%+", FSR &"+STR$~fc%+", address &"+STR$~ac%+", pc &"+STR$~pc%+" (code &"+STR$~cst%+")")
IF sc%<>5 OR kc%<>4 OR ac%<>blk%!24 OR pc%<>cst% THEN ok%=FALSE
SYS "MWC_ThreadFree",ha% : SYS "MWC_ThreadFree",hb% : SYS "MWC_ThreadFree",hc%
SYS "Wimp_SlotSize",slot0%,-1
OSCLI "MWCInfo { > "+d$+"info11 }"
f%=OPENIN(d$+"info11")
WHILE NOT EOF#f%
  l$=GET$#f%
  n%=INSTR(l$,"; after a slot SWI") : IF n% THEN PROCp("MWCInfo:"+MID$(l$,n%+1))
ENDWHILE
CLOSE#f%
SYS "XMWC_TaskExit"
PROCend
END

DEF FNmake(e%,k%)
LOCAL h%
SYS "MWC_ThreadCreate",e%,blk%,(stk%+(k%+1)*16400-16) AND NOT 7,0,0 TO h%
=h%

DEF FNwait(h%)
LOCAL t%,s%
t%=TIME
REPEAT : SYS "MWC_ThreadInfo",h% TO s% : UNTIL s%=3 OR s%=5 OR TIME-t%>300
=s%

DEF PROCdelay(cs%)
LOCAL t%
t%=TIME : REPEAT : UNTIL TIME-t%>=cs%
ENDPROC

DEF PROCasm
LOCAL pass%
DIM code% 512
FOR pass%=0 TO 2 STEP 2
P%=code%
[ OPT pass%
.ta
MOV R4,R0
LDR R0,[R4,#0]
MVN R1,#0
SWI "XWimp_SlotSize"
LDR R2,[R4,#4]
LDR R3,[R4,#8]
STR R3,[R2]
LDR R0,[R2]
MOV PC,R14
.tb
MOV R4,R0
.tbl
LDR R1,[R4,#12]
CMP R1,#0
SWIEQ &7B145
BEQ tbl
LDR R2,[R4,#16]
LDR R3,[R4,#20]
STR R3,[R2]
LDR R0,[R2]
MOV PC,R14
.tc
LDR R2,[R0,#24]
.cst
STR R2,[R2]
MOV R0,#1
MOV PC,R14
.td
SWI &7B159
CMP R1,#0
ORRNE R0,R0,#16
MOV PC,R14
]
NEXT
SYS "OS_SynchroniseCodeAreas",1,code%,code%+511
ta%=ta : tb%=tb : tc%=tc : td%=td : cst%=cst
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
PROCp(FNok(ok%)+": slot growth seen by worker threads")
SYS "OS_SetVarVal","MWC$Test11Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
END
ENDPROC

DEF PROCerr
ok%=FALSE
PROCp("FAIL: error "+REPORT$+" at line "+STR$ERL)
SYS "OS_SetVarVal","MWC$Test11Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
ENDPROC
