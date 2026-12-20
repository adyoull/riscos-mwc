10 REM MWCTest25: a worker thread reads a local disc file (OS_GBPB 3, 16
11 REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
20 REM bytes) for 3 s while its program's own task waits (INKEY): MWC can
30 REM serve those reads in other tasks' turns (0.46). Output: -out <file>.
75 Q%=0
80 ON ERROR ON ERROR OFF:PROCres("FAIL: error "+REPORT$+" at line "+STR$ERL):END
100 o$=FNenv:o$=MID$(o$,INSTR(o$," -out ")+6):IF INSTR(o$," ") THEN o$=LEFT$(o$,INSTR(o$," ")-1)
110 Q%=OPENOUT(o$)
120 SYS "OS_SWINumberFromString",,"MWC_ReadCounter" TO xrc%:xrc%+=&20000:SYS "OS_SWINumberFromString",,"MWC_ThreadExit" TO xex%:xex%+=&20000
130 DIM code% 512, blk% 128, stk% 8192
140 FOR pass%=0 TO 2 STEP 2
150 P%=code%
160 [OPT pass%
170 .th MOV R6,R0
180 MOV R5,#0
190 .lp MOV R0,#3
200 LDR R1,[R6,#12]
210 ADD R2,R6,#64
220 MOV R3,#16
230 MOV R4,#0
240 SWI &2000C
250 ADD R5,R5,#1
260 SWI xrc%
270 LDR R1,[R6,#8]
280 SUBS R0,R0,R1
290 BMI lp
300 STR R5,[R6,#4]
310 MOV R0,#0
320 SWI xex%
330 ]
340 NEXT
350 F%=OPENOUT(o$+"d"):BPUT#F%,STRING$(200,"x"):CLOSE#F%
360 F%=OPENIN(o$+"d"):blk%!12=F%
370 SYS "MWC_ReadCounter" TO c0%,c1%,rate%
380 st%=(stk%+8192) AND NOT 7
390 FOR rep%=1 TO 2
400 d%=INKEY(100)
410 blk%!4=0:SYS "MWC_ReadCounter" TO a%:blk%!8=a%+3*rate%
420 SYS "MWC_ThreadCreate",th,blk%,st%,0,0 TO h%
430 d%=INKEY(400)
440 REPEAT:SYS "MWC_ThreadInfo",h% TO s%:UNTIL s%>=3
450 SYS "MWC_ThreadFree",h%
460 PROCw("program idle (INKEY): "+STR$(blk%!4)+" reads in 3 s")
470 NEXT
480 CLOSE#F%
490 PROCres("done")
500 END
630 DEF PROCw(s$):IF Q%<>0 THEN BPUT#Q%,s$
640 ENDPROC
650 DEF PROCres(s$):PROCw(s$):IF Q%<>0 THEN CLOSE#Q%:Q%=0
660 SYS "OS_SetVarVal","MWC$Test25Res",s$,LEN s$,0,4:ENDPROC
700 DEF FNenv:LOCAL a$:SYS "OS_GetEnv" TO a$:=a$
