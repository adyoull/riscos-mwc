REM MWCTest4: MWC 0.08 (interface level 6) MWC_ThreadSuspend and
REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
REM MWC_ThreadResume, and Core0Wait's sleep counted as idle.
REM Output: SDFS::ePic.$.Test.MWC.out4, MWC$Test4Res. Multicore, 2026-12-01.
ON ERROR PROCerr : END
d$="SDFS::ePic.$.Test.MWC."
fh%=0 : ok%=TRUE : last$=""
fh%=OPENOUT(d$+"out4")
SYS "MWC_Info" TO ver%,nw%,fr%,,,,,,lvl%
PROCp("MWC version "+STR$ver%+", interface level "+STR$lvl%+", "+STR$nw%+" workers")
IF lvl%<6 THEN PROCp("FAIL: needs level 6") : ok%=FALSE : PROCend
DIM blk% 64, buf% 2048
FOR i%=0 TO 60 STEP 4 : blk%!i%=0 : NEXT
DIM stk% 3*16400
PROCasm
REM ---- a spinning thread
h%=FNmake(spin%,0)
PROCwait(20)
c%=FNstop(h%,"spinning")
a%=blk%!0 : PROCwait(10) : b%=blk%!0
PROCp("spinning, suspended: counter "+STR$a%+" then "+STR$b%+" 100 ms later; state "+STR$FNstate(h%)+"; saved pc &"+STR$~(c%!60)+" (code &"+STR$~spin%+"-&"+STR$~(spin%+64)+")")
IF a%<>b% OR FNstate(h%)<>8 OR c%!60<spin% OR c%!60>spin%+64 THEN ok%=FALSE
SYS "MWC_ThreadSuspend",h%,0 TO c2%
SYS "MWC_ThreadResume",h%
a%=blk%!0 : PROCwait(10) : b%=blk%!0
PROCp("suspended twice, resumed once: "+STR$(b%-a%)+" more (0 expected); context the same: "+STR$(c2%=c%))
IF b%<>a% OR c2%<>c% THEN ok%=FALSE
SYS "MWC_ThreadResume",h%
PROCwait(10) : b%=blk%!0
PROCp("resumed: "+STR$(b%-a%)+" more; state "+STR$FNstate(h%))
IF b%=a% OR FNstate(h%)=8 THEN ok%=FALSE
REM ---- a thread in a futex wait
h2%=FNmake(waiter%,1)
PROCwait(10)
SYS "MWC_ThreadSuspend",h2%,0 TO c%
PROCp("in a futex wait: suspended at once: "+STR$(c%<>0)+"; state "+STR$FNstate(h2%))
IF c%=0 OR FNstate(h2%)<>2 THEN ok%=FALSE
blk%!8=1 : SYS "MWC_FutexWake",blk%+8,1 TO w%
PROCwait(10)
PROCp("woken while suspended: woken "+STR$w%+", state "+STR$FNstate(h2%)+" (8), its count "+STR$(blk%!12)+" (0)")
IF FNstate(h2%)<>8 OR blk%!12<>0 THEN ok%=FALSE
SYS "MWC_ThreadResume",h2%
PROCwait(10)
PROCp("resumed: its count "+STR$(blk%!12)+", state "+STR$FNstate(h2%))
IF blk%!12=0 THEN ok%=FALSE
REM ---- a thread making SWIs (forwarded to core 0)
h3%=FNmake(swier%,2)
PROCwait(10)
c%=FNstop(h3%,"in SWIs")
a%=blk%!16 : PROCwait(10) : b%=blk%!16
PROCp("making SWIs, suspended: count "+STR$a%+" then "+STR$b%+"; state "+STR$FNstate(h3%))
IF a%<>b% OR FNstate(h3%)<>8 THEN ok%=FALSE
SYS "MWC_ThreadResume",h3%
PROCwait(10) : PROCp("resumed: "+STR$(blk%!16-b%)+" more SWIs")
IF blk%!16=b% THEN ok%=FALSE
REM ---- kill a suspended thread; errors
c%=FNstop(h%,"spinning, to kill")
SYS "MWC_Kill",h% TO n%
PROCwait(2)
PROCp("killed while suspended: "+STR$n%+" stopped, state "+STR$FNstate(h%)+" (4)")
IF FNstate(h%)<>4 THEN ok%=FALSE
SYS "XMWC_ThreadSuspend",h%,0 TO e% ;f%
IF (f% AND 1)=0 THEN ok%=FALSE : PROCp("ended thread: no error") ELSE PROCp("ended thread: error &"+STR$~(!e%)+" "+FNstr(e%+4)) : IF !e%<>&81A517 THEN ok%=FALSE
SYS "XMWC_ThreadFree",h%
blk%!8=1 : SYS "MWC_FutexWake",blk%+8,1 TO w% : PROCwait(10)
PROCp("waiter woken again (not suspended): woken "+STR$w%+", its count "+STR$(blk%!12)+" (2), state "+STR$FNstate(h2%))
blk%!4=1 : blk%!8=1 : SYS "MWC_FutexWake",blk%+8,1 TO w%
PROCwait(20)
PROCp("the end: woken "+STR$w%)
FOR k%=0 TO 1 : hh%=h2% : IF k% THEN hh%=h3%
  PROCp("ends: state "+STR$FNstate(hh%)) : IF FNstate(hh%)<>3 THEN ok%=FALSE
  SYS "XMWC_ThreadFree",hh%
NEXT
REM ---- Core0Wait's sleep counted as idle
SYS "MWC_ReadCore0",buf%,2048
i0%=buf%!16 : t0%=FNctr
FOR k%=1 TO 50 : SYS "MWC_Core0Wait",blk%+20,0,0,0 : NEXT
t1%=FNctr : SYS "MWC_ReadCore0",buf%,2048 : i1%=buf%!16
PROCp("50 core-0 waits took "+FNus(t1%-t0%)+"; core 0's idle grew by "+FNus(i1%-i0%))
IF (i1%-i0%)*2<(t1%-t0%) THEN ok%=FALSE
PROCend
END

DEF FNctr
LOCAL l%
SYS "MWC_ReadCounter" TO l%
=l%

DEF FNmake(e%,k%)
LOCAL h%
SYS "MWC_ThreadCreate",e%,blk%,(stk%+(k%+1)*16400-16) AND NOT 7,0,0 TO h%
=h%

REM suspend, then look until it's off every core (returning to USR between,
REM so core 0 serves any SWI it's in)
DEF FNstop(h%,w$)
LOCAL c%,n%,t0%
SYS "MWC_ThreadSuspend",h%,0 TO c%
t0%=FNctr
WHILE c%=0 AND n%<100000 : n%+=1 : SYS "MWC_ThreadSuspend",h%,1 TO c% : ENDWHILE
PROCp(w$+": off its core after "+STR$n%+" more looks, "+FNus(FNctr-t0%))
IF c%=0 THEN ok%=FALSE
=c%

DEF FNstate(h%)
LOCAL s%
SYS "MWC_ThreadInfo",h% TO s%
=s%

DEF PROCwait(cs%)
LOCAL t%
t%=TIME : REPEAT : UNTIL TIME-t%>=cs%
ENDPROC

DEF PROCasm
LOCAL pass%
DIM code% 512
FOR pass%=0 TO 2 STEP 2
P%=code%
[ OPT pass%
.spin
LDR R1,[R0,#0]
ADD R1,R1,#1
STR R1,[R0,#0]
LDR R1,[R0,#4]
CMP R1,#0
BEQ spin
MOV R0,#77
MOV PC,R14
.waiter
STMFD R13!,{R4,R14}
MOV R4,R0
.wloop
LDR R1,[R4,#4]
CMP R1,#0
BNE wend
ADD R0,R4,#8
MOV R1,#0
MOV R2,#0
MOV R3,#0
SWI "XMWC_FutexWait"
LDR R1,[R4,#12]
ADD R1,R1,#1
STR R1,[R4,#12]
MOV R1,#0
STR R1,[R4,#8]
B wloop
.wend
MOV R0,#77
LDMFD R13!,{R4,PC}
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
SYS "OS_SynchroniseCodeAreas",1,code%,code%+511
spin%=spin : waiter%=waiter : swier%=swier
ENDPROC

DEF FNus(t%)
=STR$(INT(t%/fr%*1E7)/10)+" us"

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
PROCp(FNok(ok%)+": suspend")
SYS "OS_SetVarVal","MWC$Test4Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
END
ENDPROC

DEF PROCerr
ok%=FALSE
PROCp("FAIL: error "+REPORT$+" at line "+STR$ERL)
SYS "OS_SetVarVal","MWC$Test4Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
ENDPROC
