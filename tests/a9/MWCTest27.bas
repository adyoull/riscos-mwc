10 REM MWCTest27: how often threads change core. N busy threads (each
11 REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
20 REM spins, reading MWC's counter now and then) run 3 s; then each one's
30 REM moves and slices (MWC_ReadThread words 12/13). N = 3 (one a worker)
40 REM and 6 (two a worker). Output: -out <file>.
75 Q%=0
80 ON ERROR ON ERROR OFF:PROCres("FAIL: error "+REPORT$+" at line "+STR$ERL):END
100 o$=FNenv:o$=MID$(o$,INSTR(o$," -out ")+6):IF INSTR(o$," ") THEN o$=LEFT$(o$,INSTR(o$," ")-1)
110 Q%=OPENOUT(o$)
120 SYS "OS_SWINumberFromString",,"MWC_ReadCounter" TO xrc%:xrc%+=&20000:SYS "OS_SWINumberFromString",,"MWC_ThreadExit" TO xex%:xex%+=&20000
130 DIM code% 256, blk% 64, stk% 8192*6, h%(6), rt% 256
140 FOR pass%=0 TO 2 STEP 2
150 P%=code%
160 [OPT pass%
170 .th MOV R6,R0
180 .lp MOV R0,#&10000
190 .l1 SUBS R0,R0,#1
200 BNE l1
210 SWI xrc%
220 LDR R1,[R6,#0]
230 SUBS R0,R0,R1
240 BMI lp
250 MOV R0,#0
260 SWI xex%
270 ]
280 NEXT
290 SYS "MWC_ReadCounter" TO c0%,c1%,rate%
300 SYS "MWC_Info" TO ,nw%
310 PROCw("workers "+STR$nw%)
320 FOR mode%=0 TO 1
330 n%=3+3*mode%
340 SYS "MWC_ReadCounter" TO a%:blk%!0=a%+3*rate%
350 FOR i%=1 TO n%:SYS "MWC_ThreadCreate",th,blk%,(stk%+8192*i%) AND NOT 7,0,0 TO h%(i%):NEXT
360 FOR i%=1 TO n%:REPEAT:SYS "MWC_ThreadInfo",h%(i%) TO s%:UNTIL s%>=3:NEXT
370 tm%=0:ts%=0
380 FOR i%=1 TO n%:SYS "MWC_ReadThread",h%(i%),rt%,256:tm%+=rt%!48:ts%+=rt%!52:SYS "MWC_ThreadFree",h%(i%):NEXT
390 PROCw(STR$n%+" busy threads, 3 s: "+STR$tm%+" moves in "+STR$ts%+" slices ("+STR$(INT(tm%*1000/ts%)/10)+"%)")
400 NEXT
410 PROCres("done")
420 END
630 DEF PROCw(s$):IF Q%<>0 THEN BPUT#Q%,s$
640 ENDPROC
650 DEF PROCres(s$):PROCw(s$):IF Q%<>0 THEN CLOSE#Q%:Q%=0
660 SYS "OS_SetVarVal","MWC$Test27Res",s$,LEN s$,0,4:ENDPROC
700 DEF FNenv:LOCAL a$:SYS "OS_GetEnv" TO a$:=a$
