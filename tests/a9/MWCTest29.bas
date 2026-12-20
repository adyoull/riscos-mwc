10 REM MWCTest29: a worker thread and a big slot with lazy task swapping.
11 REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
20 REM Core 0 writes one word in each 4 KB page of a 24 MB block; the task is
30 REM swapped out and in (a TaskWindow, 0.5 s of waiting); then a thread
40 REM reads every page (the sum must match) and writes each page's word
50 REM back, which core 0 checks. Three rounds. Needs -wimpslot 32000K.
75 Q%=0
80 ON ERROR ON ERROR OFF:PROCres("FAIL: error "+REPORT$+" at line "+STR$ERL):END
100 o$=FNenv:o$=MID$(o$,INSTR(o$," -out ")+6):IF INSTR(o$," ") THEN o$=LEFT$(o$,INSTR(o$," ")-1)
110 Q%=OPENOUT(o$)
120 SYS "OS_SWINumberFromString",,"MWC_ThreadExit" TO xex%:xex%+=&20000
130 np%=6144:DIM code% 256, blk% 64, stk% 8192, big% np%*4096+4096
140 FOR pass%=0 TO 2 STEP 2
150 P%=code%
160 [OPT pass%
170 .th MOV R6,R0:LDR R1,[R6]:LDR R2,[R6,#4]:MOV R3,#0
180 .t1 LDR R4,[R1]:ADD R3,R3,R4:ADD R1,R1,#4096:SUBS R2,R2,#1:BNE t1
190 STR R3,[R6,#8]:LDR R1,[R6]:LDR R2,[R6,#4]:LDR R5,[R6,#12]
200 .t2 STR R5,[R1,#4]:ADD R5,R5,#3:ADD R1,R1,#4096:SUBS R2,R2,#1:BNE t2
210 MOV R0,#0:SWI xex%
220 ]
230 NEXT
240 lz%=-1:IF FNrol=0 THEN SYS "XOS_AMBControl",5,-1 TO ,lz%;f%
245 IF lz%=-1 THEN PROCw("lazy task swapping: not asked (RISC OS on Linux)") ELSE PROCw("lazy task swapping "+STR$lz%)
250 b%=(big%+4095) AND NOT 4095:bad%=0
260 FOR rnd%=1 TO 3
270 e%=0:FOR p%=0 TO np%-1:v%=p%*7+rnd%:b%!(p%*4096)=v%:e%+=v%:NEXT
280 t%=TIME+50:REPEAT:UNTIL TIME>t%
290 blk%!0=b%:blk%!4=np%:blk%!8=0:blk%!12=rnd%*1000
300 SYS "MWC_ThreadCreate",th,blk%,(stk%+8192) AND NOT 7,0,0 TO h%
310 REPEAT:SYS "MWC_ThreadInfo",h% TO s%:UNTIL s%>=3
320 SYS "MWC_ThreadFree",h%
330 w%=0:FOR p%=0 TO np%-1:IF b%!(p%*4096+4)<>rnd%*1000+3*p% THEN w%+=1
340 NEXT
350 IF blk%!8<>e% OR w%<>0 THEN bad%+=1
360 PROCw("round "+STR$rnd%+": thread sum "+STR$blk%!8+" (expected "+STR$e%+"), pages written wrong "+STR$w%+", thread state "+STR$s%)
370 NEXT
380 IF bad%=0 THEN PROCres("PASS") ELSE PROCres("FAIL: "+STR$bad%+" rounds wrong")
390 END
630 DEF PROCw(s$):IF Q%<>0 THEN BPUT#Q%,s$
640 ENDPROC
650 DEF PROCres(s$):PROCw(s$):IF Q%<>0 THEN CLOSE#Q%:Q%=0
660 SYS "OS_SetVarVal","MWC$Test29Res",s$,LEN s$,0,4:ENDPROC
700 DEF FNenv:LOCAL a$:SYS "OS_GetEnv" TO a$:=a$
710 DEF FNrol:LOCAL n%:SYS "XOS_ReadVarVal","IXFS$HardDisc4",0,-1,0,0 TO ,,n%:=n%<>0
