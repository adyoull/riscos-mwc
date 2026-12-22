REM Checks the BASIC library on this machine: PASS or FAIL.
REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
ON ERROR PRINT REPORT$;" at ";ERL:END
LIBRARY "<MWCJobs$Dir>.MWCJobs"
PROCmwcj_init
N%=20000:bad%=0
DIM a% N%*4,c% 256
FOR O%=0 TO 2 STEP 2
P%=c%
[OPT O%
.add% MOV R2,#20
.a1% SUBS R2,R2,#1
BNE a1%
LDR R3,[R0,R1,LSL #2]
ADD R3,R3,#1
STR R3,[R0,R1,LSL #2]
MOV PC,R14
.crash% MVN R2,#15
CMP R1,#5
STREQ R1,[R2]
MOV PC,R14
]
NEXT
SYS "OS_SynchroniseCodeAreas",1,c%,P%-4
n%=FNmwcj_cores
PRINT "MWCJobs for BASIC: ";n%;" worker cores"
FOR I%=0 TO N%-1:a%!(I%*4)=0:NEXT
PROCt("core 0",-1,FALSE)
PROCt("1 worker",1,FALSE)
PROCt("all workers",0,FALSE)
PROCt("all and core 0 (wait)",0,TRUE)
b%=0:FOR I%=0 TO N%-1:IF a%!(I%*4)<>4 THEN b%+=1
NEXT
PRINT "  items not done exactly once each time: ";b%:IF b% THEN bad%+=1
PROCmwcj_start(add%,a%,N%,0):PROCmwcj_end
l%=FNmwcj_poll(1):PRINT "  stopped early, polled after: ";l%:IF l% THEN bad%+=1
PROCmwcj_start(add%,a%,0,0):l%=FNmwcj_poll(1):PROCmwcj_end:IF l% THEN bad%+=1
IF n%>0 THEN
  PROCmwcj_start(crash%,0,100,0)
  REPEAT l%=FNmwcj_poll(5):UNTIL l%<=0
  PROCmwcj_end
  PRINT "  a job that crashes gives ";l%:IF l%<>-1 THEN bad%+=1
ENDIF
IF bad% THEN PRINT "FAIL" ELSE PRINT "PASS"
END

DEF PROCt(n$,t%,w%)
LOCAL l%,t0%
t0%=FNmwcj_now
PROCmwcj_start(add%,a%,N%,t%)
IF w% THEN l%=FNmwcj_wait ELSE REPEAT l%=FNmwcj_poll(5):UNTIL l%<=0
PROCmwcj_end
PRINT "  ";n$;": ";(FNmwcj_now-t0%)*10;" ms, result ";l%:IF l% THEN bad%+=1
ENDPROC
