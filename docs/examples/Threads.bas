REM Threads: an MWC example. Three threads on the worker cores, by SWI.
REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
REM The same routine runs on core 0 when MWC isn't loaded.
ON ERROR PROCtidy : REPORT : PRINT " at line ";ERL : END
jobs%=3 : loops%=100000000 : mwc%=FALSE
DIM code% 256, block% 16*jobs%, stack% 4096*jobs%+8, thread%(jobs%)
PROCassemble
PROCfindmwc
FOR j%=0 TO jobs%-1 : block%!(j%*16)=j%+1 : block%!(j%*16+4)=loops% : NEXT
start%=TIME
IF mwc% THEN PROCthreads ELSE PROCcore0
PRINT "Results &";~block%!8;" &";~block%!24;" &";~block%!40;" in ";(TIME-start%)/100;" s"
END

REM Is MWC there, and new enough? (SYS "XMWC_Info" itself stops with an error
REM when there's no such SWI, so ask for the number first)
DEF PROCfindmwc
LOCAL n%,f%,cores%,level%
SYS "XOS_SWINumberFromString",,"MWC_Info" TO n%;f%
IF f% AND 1 THEN PRINT "No MWC: core 0 does the work" : ENDPROC
SYS "MWC_Info" TO ,cores%,,,,,,,level%
PRINT "MWC level ";level%;", ";cores%;" worker cores"
mwc%=TRUE
ENDPROC

DEF PROCthreads
LOCAL j%,s%,busy%
FOR j%=0 TO jobs%-1
  REM entry, argument, top of its stack (8-byte aligned), flags, thread pointer
  SYS "MWC_ThreadCreate",work%,block%+j%*16,(stack%+4096*(j%+1)) AND NOT 7,0,0 TO thread%(j%)
NEXT
REM (a desktop program would look on null events, and carry on polling)
REPEAT
  busy%=0
  FOR j%=0 TO jobs%-1
    SYS "MWC_ThreadInfo",thread%(j%) TO s%
    IF s%<3 OR s%>5 THEN busy%+=1 : REM 3 finished, 4 killed, 5 faulted
    IF s%=5 THEN ERROR 1,"A thread faulted: see *MWCInfo"
  NEXT
UNTIL busy%=0
FOR j%=0 TO jobs%-1 : SYS "MWC_ThreadFree",thread%(j%) : NEXT
PROCtidy
ENDPROC

DEF PROCcore0
LOCAL j%
FOR j%=0 TO jobs%-1 : A%=block%+j%*16 : CALL work% : NEXT
ENDPROC

REM Stop any threads before BASIC takes their memory back
DEF PROCtidy
IF mwc% THEN mwc%=FALSE : SYS "XMWC_TaskExit"
ENDPROC

REM The work: R0 = a block of {seed, loops, result}. Returning ends the thread.
DEF PROCassemble
LOCAL pass%
FOR pass%=0 TO 2 STEP 2
P%=code%
[ OPT pass%
.work%
LDMIA R0,{R1,R2}
.loop
EOR R1,R1,R1,LSL #13
EOR R1,R1,R1,LSR #17
EOR R1,R1,R1,LSL #5
SUBS R2,R2,#1
BNE loop
STR R1,[R0,#8]
MOV PC,R14
]
NEXT
ENDPROC
