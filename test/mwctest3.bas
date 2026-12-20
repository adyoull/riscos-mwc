REM MWCTest3: MWC 0.06 (interface level 5) MWC_CacheOp, on core 0 and on a
REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
REM worker thread. Output: SDFS::ePic.$.Test.MWC.out3, MWC$Test3Res.
REM Multicore, 2026-12-01.
ON ERROR PROCerr : END
d$="SDFS::ePic.$.Test.MWC."
fh%=0 : ok%=TRUE : last$=""
SYS "XOS_Module",18,"MWC" TO ;f%
IF f% AND 1 THEN SYS "OS_Module",1,d$+"MWC"
fh%=OPENOUT(d$+"out3")
SYS "MWC_Info" TO ver%,nw%,fr%,,,,,,lvl%
PROCp("MWC version "+STR$ver%+", interface level "+STR$lvl%+", "+STR$nw%+" workers")
IF lvl%<5 THEN PROCp("fail: needs level 5") : ok%=FALSE : PROCend
sz%=8*1024*1024
DIM raw% sz%+8192 : b%=(raw%+4095) AND NOT 4095
FOR i%=0 TO sz%-4 STEP 4096 : b%!i%=i% : NEXT
DIM blk% 64, stk% 16400 : sp%=(stk%+16384) AND NOT 7
PROCasm
wk%=waker-code% : c0t%=c0try-code%
REM ---- core 0
FOR op%=0 TO 2
  SYS "MWC_ReadCounter" TO c0%
  SYS "MWC_CacheOp",op%,b%,b%+sz% TO r0%,r1%,r2%
  SYS "MWC_ReadCounter" TO c1%
  PROCp("core 0: op "+STR$op%+" on 8 MB took "+FNus(c1%-c0%)+"; registers back "+STR$r0%+" &"+STR$~r1%+" &"+STR$~r2%)
  IF r0%<>op% OR r1%<>b% OR r2%<>b%+sz% THEN ok%=FALSE
NEXT
SYS "MWC_CacheOp",0,b%,b% TO r0%
PROCp("core 0: an empty range is fine")
PROCbad(0,&4000000,&4001000,21,"64 MB up (not mapped)")
PROCbad(3,b%,b%+64,20,"op 3")
PROCbad(2,&FC000000,&FC001000,21,"invalidate the ROM (not writable)")
PROCbad(0,b%,b%+&20000000,20,"512 MB")
PROCedges(0)
REM ---- a worker
PROCthread(0,b%,b%+sz%,20)
IF blk%!16<>0 OR blk%!24<>0 THEN ok%=FALSE
PROCp("worker: op 0 on 8 MB, 20 times: "+STR$(blk%!16)+" errors, "+STR$(blk%!24)+" changed registers; "+FNus(dt%/20)+" each (with the thread's start)")
PROCthread(1,b%,b%+sz%,20)
IF blk%!16<>0 OR blk%!24<>0 THEN ok%=FALSE
PROCp("worker: op 1 on 8 MB, 20 times: "+STR$(blk%!16)+" errors, "+STR$(blk%!24)+" changed registers; "+FNus(dt%/20)+" each")
PROCthread(0,&4000000,&4001000,1)
e%=blk%!20
IF blk%!16<>1 THEN ok%=FALSE : PROCp("worker: 64 MB up gave no error") ELSE PROCp("worker: 64 MB up: error &"+STR$~(!e%)+" "+FNstr(e%+4)) : IF !e%<>&81A515 THEN ok%=FALSE
PROCedges(1)
PROCcross
PROCc0wait
PROCend
END

REM MWC_Core0Wait: core 0 waits for a worker's FutexWake
DEF PROCc0wait
LOCAL w%,r%,n3%,c0%,c1%,h%,st%,res%,t0%,tr%,woke%,diff%,t%,dl%,dh%,k%
DIM w% 4
!w%=5 : SYS "MWC_Core0Wait",w%,0,0,0 TO r%
PROCp("core 0 wait: word differs: "+STR$r%) : IF r%<>1 THEN ok%=FALSE
!w%=0 : SYS "MWC_ReadCounter" TO dl%,dh% : SYS "MWC_Core0Wait",w%,0,dl%,dh% TO r%
PROCp("core 0 wait: deadline already passed: "+STR$r%) : IF r%<>4 THEN ok%=FALSE
SYS "MWC_ReadCounter" TO c0% : SYS "MWC_Core0Wait",w%,0,0,0 TO r% : SYS "MWC_ReadCounter" TO c1%
PROCp("core 0 wait: nothing to wake it: "+STR$r%+" after "+FNus(c1%-c0%)) : IF r%<>3 THEN ok%=FALSE
SYS "MWC_ReadCounter" TO c0%,dh% : k%=c0%+fr% DIV 50 : IF k%<c0% THEN dh%+=1
n3%=0 : REPEAT : SYS "MWC_Core0Wait",w%,0,k%,dh% TO r% : n3%+=1 : UNTIL r%<>3 OR n3%>100
SYS "MWC_ReadCounter" TO c1%
PROCp("core 0 wait: a 20 ms deadline: "+STR$r%+" after "+FNus(c1%-c0%)+" ("+STR$n3%+" calls)") : IF r%<>4 THEN ok%=FALSE
woke%=0 : diff%=0
FOR tr%=1 TO 10
  !w%=0 : blk%!0=w% : blk%!4=200000*tr% : blk%!8=-1
  SYS "MWC_ReadCounter" TO c0%
  SYS "MWC_ThreadCreate",code%+wk%,blk%,sp%,0,0 TO h%
  n3%=0 : REPEAT : SYS "MWC_Core0Wait",w%,0,0,0 TO r% : IF r%=3 THEN n3%+=1
  UNTIL r%<>3 OR n3%>5000
  SYS "MWC_ReadCounter" TO c1%
  IF r%=0 THEN woke%+=1 ELSE IF r%=1 THEN diff%+=1 ELSE ok%=FALSE
  t0%=TIME : REPEAT : SYS "MWC_ThreadInfo",h% TO st% : UNTIL (st%>=3 AND st%<6) OR TIME-t0%>300
  SYS "MWC_ThreadInfo",h% TO st%,res%
  IF tr%<=3 OR tr%=10 THEN PROCp("core 0 wait for a worker, try "+STR$tr%+": "+STR$r%+" after "+FNus(c1%-c0%)+", "+STR$n3%+" other interrupts; word "+STR$!w%+", the worker's FutexWake gave "+STR$(blk%!8))
  IF st%<>3 OR res%<>77 OR !w%<>1 THEN ok%=FALSE
  SYS "XMWC_ThreadFree",h%
NEXT
PROCp("core 0 wait for a worker: woken "+STR$woke%+" times, word already changed "+STR$diff%+" times, of 10")
IF woke%=0 THEN ok%=FALSE
blk%!20=0
SYS "MWC_ThreadCreate",code%+c0t%,blk%,sp%,0,0 TO h%
t0%=TIME : REPEAT : SYS "MWC_ThreadInfo",h% TO st% : UNTIL (st%>=3 AND st%<6) OR TIME-t0%>300
e%=blk%!20
IF e%=0 THEN PROCp("worker: Core0Wait gave no error") : ok%=FALSE ELSE PROCp("worker: Core0Wait: error &"+STR$~(!e%)+" "+FNstr(e%+4)) : IF !e%<>&81A516 THEN ok%=FALSE
SYS "XMWC_ThreadFree",h%
ENDPROC

DEF PROCend
PROCp(FNok(ok%)+": cacheop")
SYS "OS_SetVarVal","MWC$Test3Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
END
ENDPROC

REM a bad call on core 0 must give that error, not abort
DEF PROCbad(op%,s%,e%,n%,w$)
LOCAL r%,fl%
SYS "XMWC_CacheOp",op%,s%,e% TO r% ;fl%
IF (fl% AND 1)=0 THEN PROCp("core 0: "+w$+": no error") : ok%=FALSE : ENDPROC
PROCp("core 0: "+w$+": error &"+STR$~(!r%)+" "+FNstr(r%+4))
IF !r%<>&81A500+n% THEN ok%=FALSE
ENDPROC

REM an invalidate of b%+5 to b%+4096+7 must keep the bytes outside it that
REM share its first and last lines (they're cleaned first). w%=1: on a worker
DEF PROCedges(w%)
LOCAL i%,o%,x%,bad%
FOR i%=0 TO 8188 STEP 4 : b%!i%=&5A5A5A5A : NEXT
SYS "MWC_CacheOp",1,b%,b%+8192
FOR i%=0 TO 8188 STEP 4 : b%!i%=i% : NEXT
IF w% THEN PROCthread(2,b%+5,b%+4096+7,1) ELSE SYS "MWC_CacheOp",2,b%+5,b%+4096+7
bad%=0
FOR o%=0 TO 4 : x%=((o% AND NOT 3)>>>(8*(o% AND 3))) AND 255 : IF b%?o%<>x% THEN bad%+=1
NEXT
FOR o%=4096+7 TO 4096+63 : x%=((o% AND NOT 3)>>>(8*(o% AND 3))) AND 255 : IF b%?o%<>x% THEN bad%+=1
NEXT
IF w% THEN PROCp("worker: invalidate with partial lines: "+STR$bad%+" bytes outside it lost") ELSE PROCp("core 0: invalidate with partial lines: "+STR$bad%+" bytes outside it lost")
IF bad% THEN ok%=FALSE
ENDPROC

REM core 0 writes 4 KB (in its cache, not yet in memory); a worker
REM invalidates it. If that reaches core 0's cache, core 0 then reads the
REM old values from memory. (Some lines may have been written back first.)
DEF PROCcross
LOCAL i%,old%,new%
FOR i%=0 TO 4092 STEP 4 : b%!(8192+i%)=&5A5A5A5A : NEXT
SYS "MWC_CacheOp",1,b%+8192,b%+12288
FOR i%=0 TO 4092 STEP 4 : b%!(8192+i%)=i% : NEXT
PROCthread(2,b%+8192,b%+12288,1)
old%=0 : new%=0
FOR i%=0 TO 4092 STEP 4 : IF b%!(8192+i%)=&5A5A5A5A THEN old%+=1 ELSE IF b%!(8192+i%)=i% THEN new%+=1
NEXT
PROCp("worker invalidates what core 0 wrote: core 0 then reads "+STR$old%+" old words (from memory), "+STR$new%+" of its own (of 1024)")
ENDPROC

REM run the thread code: op%, start, end, repeats; dt% = counter ticks
DEF PROCthread(op%,s%,e%,n%)
LOCAL h%,st%,res%,c0%,c1%,t0%
blk%!0=op% : blk%!4=s% : blk%!8=e% : blk%!12=n% : blk%!16=0 : blk%!20=0 : blk%!24=0
SYS "MWC_ReadCounter" TO c0%
SYS "MWC_ThreadCreate",code%,blk%,sp%,0,0 TO h%
t0%=TIME : REPEAT : SYS "MWC_ThreadInfo",h% TO st% : UNTIL (st%>=3 AND st%<6) OR TIME-t0%>1000
SYS "MWC_ReadCounter" TO c1%
dt%=c1%-c0%
SYS "MWC_ThreadInfo",h% TO st%,res%
IF st%<>3 OR res%<>77 THEN PROCp("worker: thread state "+STR$st%+", result "+STR$res%) : ok%=FALSE
SYS "XMWC_ThreadFree",h%
ENDPROC

DEF PROCasm
LOCAL pass%
DIM code% 1024
FOR pass%=0 TO 2 STEP 2
P%=code%
[ OPT pass%
STMFD R13!,{R4-R11,R14}
MOV R11,R0
LDR R10,[R11,#12]
.lp
LDR R0,[R11,#0]
LDR R1,[R11,#4]
LDR R2,[R11,#8]
SWI "XMWC_CacheOp"
BVC good
STR R0,[R11,#20]
LDR R3,[R11,#16]
ADD R3,R3,#1
STR R3,[R11,#16]
B nxt
.good
LDR R3,[R11,#0]
CMP R0,R3
LDREQ R3,[R11,#4]
CMPEQ R1,R3
LDREQ R3,[R11,#8]
CMPEQ R2,R3
LDRNE R3,[R11,#24]
ADDNE R3,R3,#1
STRNE R3,[R11,#24]
.nxt
SUBS R10,R10,#1
BNE lp
MOV R0,#77
LDMFD R13!,{R4-R11,PC}
.waker
STMFD R13!,{R4-R11,R14}
MOV R11,R0
LDR R10,[R11,#4]
.spin
SUBS R10,R10,#1
BNE spin
LDR R0,[R11,#0]
MOV R1,#1
STR R1,[R0]
MOV R1,#1
SWI "XMWC_FutexWake"
STR R0,[R11,#8]
MOV R0,#77
LDMFD R13!,{R4-R11,PC}
.c0try
STMFD R13!,{R4-R11,R14}
MOV R11,R0
ADD R0,R11,#32
MOV R1,#0
MOV R2,#0
MOV R3,#0
SWI "XMWC_Core0Wait"
MOVVC R0,#0
STR R0,[R11,#20]
MOV R0,#77
LDMFD R13!,{R4-R11,PC}
]
NEXT
SYS "OS_SynchroniseCodeAreas",1,code%,code%+1023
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

DEF PROCerr
ok%=FALSE
PROCp("FAIL: error "+REPORT$+" at line "+STR$ERL)
SYS "OS_SetVarVal","MWC$Test3Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
ENDPROC
