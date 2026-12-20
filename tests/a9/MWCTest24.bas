10 REM MWCTest24: SWIs a worker thread gets core 0 to run in 3 s (OS_ConvertHex8,
11 REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
20 REM a round trip each), with the program's own task idle (INKEY: the desktop
30 REM idles) and busy. Output: -out <file>.
75 Q%=0
80 ON ERROR ON ERROR OFF:PROCres("FAIL: error "+REPORT$+" at line "+STR$ERL):END
100 o$=FNenv:o$=MID$(o$,INSTR(o$," -out ")+6):IF INSTR(o$," ") THEN o$=LEFT$(o$,INSTR(o$," ")-1)
110 Q%=OPENOUT(o$)
120 SYS "OS_SWINumberFromString",,"MWC_ReadCounter" TO xrc%:xrc%+=&20000:SYS "OS_SWINumberFromString",,"MWC_ThreadExit" TO xex%:xex%+=&20000
130 DIM code% 512, blk% 128, stk% 8192
140 FOR pass%=0 TO 2 STEP 2
150 P%=code%
160 [OPT pass%
170 .th MOV R4,R0
180 MOV R5,#0
190 .lp ADD R0,R4,#0
200 ADD R1,R4,#64
210 MOV R2,#16
220 SWI &200D4
230 ADD R5,R5,#1
240 SWI xrc%
250 LDR R1,[R4,#8]
260 SUBS R0,R0,R1
270 BMI lp
280 STR R5,[R4,#4]
290 MOV R0,#0
300 SWI xex%
310 ]
320 NEXT
330 SYS "MWC_ReadCounter" TO c0%,c1%,rate%
340 st%=(stk%+8192) AND NOT 7
350 FOR rep%=1 TO 2
360 FOR mode%=0 TO 1
370 IF mode%=0 THEN m$="program idle (INKEY)" ELSE m$="program busy        "
380 IF mode%=0 THEN d%=INKEY(200) ELSE t%=TIME:REPEAT UNTIL TIME>=t%+100
390 blk%!4=0:SYS "MWC_ReadCounter" TO a%:blk%!8=a%+3*rate%
400 SYS "MWC_ThreadCreate",th,blk%,st%,0,0 TO h%
410 IF mode%=0 THEN d%=INKEY(400) ELSE t%=TIME:REPEAT UNTIL TIME>=t%+400
420 REPEAT:SYS "MWC_ThreadInfo",h% TO s%:UNTIL s%>=3
430 SYS "MWC_ThreadFree",h%
440 PROCw(m$+": "+STR$(blk%!4)+" SWIs in 3 s")
450 NEXT
460 NEXT
470 PROCres("done")
480 END
630 DEF PROCw(s$):IF Q%<>0 THEN BPUT#Q%,s$
640 ENDPROC
650 DEF PROCres(s$):PROCw(s$):IF Q%<>0 THEN CLOSE#Q%:Q%=0
660 SYS "OS_SetVarVal","MWC$Test24Res",s$,LEN s$,0,4:ENDPROC
700 DEF FNenv:LOCAL a$:SYS "OS_GetEnv" TO a$:=a$
