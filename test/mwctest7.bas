REM MWCTest7: what an RMLoad of MWC (or RMKill) does to a running task
REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
REM that has used it. Its exit handler points into MWC's code, with r12 its
REM task record. 0.10 and before freed both (stale handler: FAIL, put back
REM safely here); 0.11 refuses ("MWC is in use"). TestAgent RMLoads MWC
REM between MWC$T7Ready and MWC$T7Go.
REM Output: SDFS::ePic.$.Test.MWC.out7, MWC$Test7Res. Multicore, 2026-12-02.
ON ERROR PROCerr : END
d$="SDFS::ePic.$.Test.MWC."
fh%=0 : ok%=TRUE : last$="" : h0%=0 : r0%=0
fh%=OPENOUT(d$+"out7")
SYS "MWC_Info" TO ver%
PROCp("MWC version "+STR$ver%)
SYS "OS_ChangeEnvironment",11,0,0,0 TO ,h0%,r0%
DIM blk% 64, stk% 4100
PROCasm
SYS "MWC_ThreadCreate",ret%,blk%,(stk%+4096) AND NOT 7,0,0 TO h%
t%=TIME : REPEAT : SYS "MWC_ThreadInfo",h% TO st% : UNTIL st%=3 OR TIME-t%>100
SYS "OS_ChangeEnvironment",11,0,0,0 TO ,h1%,r1%
b1%=FNbase
PROCp("exit handler &"+STR$~h0%+" before, &"+STR$~h1%+" (r12 &"+STR$~r1%+") after a thread; MWC at &"+STR$~b1%)
SYS "OS_SetVarVal","MWC$T7Ready","1",1,0,4
t%=TIME : REPEAT : SYS "XOS_ReadVarVal","MWC$T7Go",blk%,8,0,3 TO ,,n% ;f% : UNTIL (f% AND 1)=0 OR TIME-t%>6000
SYS "OS_ChangeEnvironment",11,0,0,0 TO ,h2%,r2%
b2%=FNbase
PROCp("after the RMLoad: exit handler &"+STR$~h2%+", MWC at &"+STR$~b2%)
SYS "XMWC_ThreadInfo",h% TO st% ;f%
IF f% AND 1 THEN PROCp("our thread's handle: gone") ELSE PROCp("our thread's handle: state "+STR$st%)
IF h2%=h1% AND b2%<>b1% THEN
  PROCp("FAIL: the exit handler points into the old MWC's freed code; put back by hand")
  SYS "OS_ChangeEnvironment",11,h0%,r0%,0
  ok%=FALSE
ELSE
  IF b2%<>b1% THEN PROCp("MWC was replaced, but the handler isn't stale") ELSE PROCp("MWC wasn't replaced (refused while this task runs)")
  SYS "XMWC_ThreadFree",h%
  SYS "XMWC_TaskExit"
ENDIF
PROCend
END

DEF FNbase
LOCAL b%,f%
SYS "XOS_Module",18,"MWC" TO ,,,b% ;f%
IF f% AND 1 THEN =0
=b%

DEF PROCasm
LOCAL pass%
DIM code% 16
P%=code%
[ OPT 2
.ret
MOV R0,#7
MOV PC,R14
]
ret%=ret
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
PROCp(FNok(ok%)+": RMLoad under a running task")
SYS "OS_SetVarVal","MWC$Test7Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
END
ENDPROC

DEF PROCerr
ok%=FALSE
PROCp("FAIL: error "+REPORT$+" at line "+STR$ERL)
IF h0% THEN SYS "XOS_ChangeEnvironment",11,h0%,r0%,0
SYS "OS_SetVarVal","MWC$Test7Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
ENDPROC
