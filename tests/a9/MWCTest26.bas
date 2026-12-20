10 REM MWCTest26: MWC's clock hold (b83) with someone else holding too. A
11 REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
20 REM worker spins 0.5 s; 'slow'/'fast' speed indices (Portable_Speed2 9)
30 REM are read during and 2 s after. Cases: A nobody else; B 'slow' already
40 REM 'fast' (as Reel holds it); C 'slow' changed while MWC holds it.
50 REM Output: -out <file>. Puts the starting 'slow' back at the end.
75 Q%=0:s0%=-1
80 ON ERROR ON ERROR OFF:PROCsetslow(s0%):PROCres("FAIL: error "+REPORT$+" at line "+STR$ERL):END
100 o$=FNenv:o$=MID$(o$,INSTR(o$," -out ")+6):IF INSTR(o$," ") THEN o$=LEFT$(o$,INSTR(o$," ")-1)
110 Q%=OPENOUT(o$)
120 SYS "OS_SWINumberFromString",,"MWC_ThreadExit" TO xex%:xex%+=&20000
130 DIM code% 256, stk% 8192
140 FOR pass%=0 TO 2 STEP 2
150 P%=code%
160 [OPT pass%
170 .th MOV R0,#&1E000000
180 .l1 SUBS R0,R0,#1
190 BNE l1
200 MOV R0,#0
210 SWI xex%
220 ]
230 NEXT
240 st%=(stk%+8192) AND NOT 7
250 SYS "Portable_Speed2",9 TO ,s0%,f0%
260 PROCw("start: slow "+STR$s0%+" fast "+STR$f0%)
270 ok%=TRUE
280 REM A
290 PROCrun(-1):IF FNslow<>s0% THEN ok%=FALSE:PROCw("A: slow not put back")
300 REM B: someone else holds 'slow' at 'fast'
310 PROCsetslow(f0%):PROCrun(-1):IF FNslow<>f0% THEN ok%=FALSE:PROCw("B: MWC undid the other holder")
320 PROCsetslow(s0%)
330 REM C: 'slow' changed to 1 while MWC holds it
340 IF f0%<2 THEN PROCw("C: skipped (two speeds: no other value to change to)") ELSE PROCrun(1):IF FNslow<>1 THEN ok%=FALSE:PROCw("C: MWC overwrote the change")
350 PROCsetslow(s0%)
360 PROCw("end: slow "+STR$FNslow)
370 IF ok% THEN PROCres("pass: MWC's clock hold leaves other holders and changes alone") ELSE PROCres("FAIL: see above")
380 END
390 DEF PROCrun(c%)
400 LOCAL h%,s%,t%
410 SYS "MWC_ThreadCreate",th,0,st%,0,0 TO h%
420 t%=TIME:REPEAT UNTIL TIME>=t%+20
430 PROCw("  during: slow "+STR$FNslow)
440 IF c%>=0 THEN PROCsetslow(c%):PROCw("  changed slow to "+STR$c%)
450 REPEAT:SYS "MWC_ThreadInfo",h% TO s%:UNTIL s%>=3
460 SYS "MWC_ThreadFree",h%
470 t%=TIME:REPEAT UNTIL TIME>=t%+200
480 PROCw("  2 s after: slow "+STR$FNslow)
490 ENDPROC
500 DEF FNslow:LOCAL s%:SYS "Portable_Speed2",9 TO ,s%:=s%
510 DEF PROCsetslow(i%):IF i%<0 THEN ENDPROC ELSE SYS "Portable_Speed2",8,i%,f0%:ENDPROC
630 DEF PROCw(s$):IF Q%<>0 THEN BPUT#Q%,s$
640 ENDPROC
650 DEF PROCres(s$):PROCw(s$):IF Q%<>0 THEN CLOSE#Q%:Q%=0
660 SYS "OS_SetVarVal","MWC$Test26Res",s$,LEN s$,0,4:ENDPROC
700 DEF FNenv:LOCAL a$:SYS "OS_GetEnv" TO a$:=a$
