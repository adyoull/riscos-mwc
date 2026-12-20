10 REM MWCTest23b: does the CPU clock drop while core 0 waits? A fixed loop
11 REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
20 REM (N times SUBS/BNE) timed with MWC_ReadCounter on core 0 and on a
30 REM worker: after 1 s busy, after 2 s in MWC_Core0Wait, after 2 s of
40 REM INKEY (the desktop idle). Output: -out <file>.
75 Q%=0
80 ON ERROR ON ERROR OFF:PROCres("FAIL: error "+REPORT$+" at line "+STR$ERL):END
100 o$=FNenv:o$=MID$(o$,INSTR(o$," -out ")+6):IF INSTR(o$," ") THEN o$=LEFT$(o$,INSTR(o$," ")-1)
110 Q%=OPENOUT(o$)
120 SYS "OS_SWINumberFromString",,"MWC_ReadCounter" TO xrc%:xrc%+=&20000:SYS "OS_SWINumberFromString",,"MWC_ThreadExit" TO xex%:xex%+=&20000
130 DIM code% 512, blk% 64, stk% 8192
135 N%=200000000
140 FOR pass%=0 TO 2 STEP 2
150 P%=code%
160 [OPT pass%
170 .lp MOV R0,#N% AND &FF000000
175 ORR R0,R0,#N% AND &FF0000
176 ORR R0,R0,#N% AND &FF00
177 ORR R0,R0,#N% AND &FF
180 .l1 SUBS R0,R0,#1
190 BNE l1
200 MOV PC,R14
210 .th MOV R4,R0
220 SWI xrc%
230 STR R0,[R4,#0]
240 BL lp
250 SWI xrc%
260 STR R0,[R4,#4]
270 MOV R0,#0
280 SWI xex%
290 ]
300 NEXT
310 SYS "MWC_ReadCounter" TO c0%,c1%,rate%
320 PROCw("counter "+STR$rate%+" Hz; loop of "+STR$N%+" SUBS/BNE")
330 st%=(stk%+8192) AND NOT 7
340 FOR rep%=1 TO 3
350 FOR mode%=0 TO 2
360 IF mode%=0 THEN m$="after 1 s busy     " :t%=TIME:REPEAT UNTIL TIME>=t%+100
370 IF mode%=1 THEN m$="after 2 s Core0Wait":PROCc0wait(2)
380 IF mode%=2 THEN m$="after 2 s INKEY    ":dummy%=INKEY(200)
390 SYS "MWC_ReadCounter" TO a%:CALL lp:SYS "MWC_ReadCounter" TO b%
400 c0=FNd(b%,a%)/rate%*1E6
410 IF mode%=0 THEN t%=TIME:REPEAT UNTIL TIME>=t%+100
420 IF mode%=1 THEN PROCc0wait(2)
430 IF mode%=2 THEN dummy%=INKEY(200)
440 blk%!0=0:blk%!4=0
450 SYS "MWC_ThreadCreate",th,blk%,st%,0,0 TO h%
460 REPEAT:SYS "MWC_ThreadInfo",h% TO s%:UNTIL s%>=3
470 SYS "MWC_ThreadFree",h%
480 wk=FNd(blk%!4,blk%!0)/rate%*1E6
490 PROCw(m$+": core 0 "+STR$INT(c0)+" us ("+STR$INT(N%*2/c0)+" M-instr/s), worker "+STR$INT(wk)+" us ("+STR$INT(N%*2/wk)+" M-instr/s)")
500 NEXT
510 NEXT
520 PROCres("done")
530 END
540 DEF PROCc0wait(s%)
550 LOCAL lo%,hi%,t,r%
560 SYS "MWC_ReadCounter" TO lo%,hi%
570 t=FNu(lo%)+FNu(hi%)*2^32+s%*rate%
580 hi%=INT(t/2^32):t=t-hi%*2^32:IF t>=2^31 THEN t=t-2^32
590 lo%=t:blk%!32=0
600 REPEAT:SYS "MWC_Core0Wait",blk%+32,0,lo%,hi% TO r%:UNTIL r%=4
610 ENDPROC
620 DEF FNu(x%):IF x%<0 THEN =x%+2^32 ELSE =x%
630 DEF PROCw(s$):IF Q%<>0 THEN BPUT#Q%,s$
640 ENDPROC
650 DEF PROCres(s$):PROCw(s$):IF Q%<>0 THEN CLOSE#Q%:Q%=0
660 SYS "OS_SetVarVal","MWC$Test23bRes",s$,LEN s$,0,4:ENDPROC
670 DEF FNd(x%,y%):LOCAL d:d=x%:d=d-y%:IF d<-2^31 THEN d+=2^32
680 IF d>2^31 THEN d-=2^32
690 =d
700 DEF FNenv:LOCAL a$:SYS "OS_GetEnv" TO a$:=a$
