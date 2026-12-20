10 REM MWCTest19a (MWC 0.47b, interface level 15): on any MWC build, the
11 REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
20 REM Cortex-A9 one too (no user-readable counter: everything through
30 REM MWC_ReadCounter). (1) How soon a new thread starts on an idle worker
40 REM (workers asleep 20 cs first): the A9 build rings a sleeping worker's
50 REM doorbell; without it a start waited for the 1 ms tick. (2) A futex wait
60 REM with a 100 ms deadline times out on time (result 4).
70 REM Output: -out <file>, and MWC$Test19aRes.
75 Q%=0
80 ON ERROR ON ERROR OFF:PROCres("FAIL: error "+REPORT$+" at line "+STR$ERL):END
90 skip%=INSTR(FNenv," skip")>0
100 o$=FNenv:o$=MID$(o$,INSTR(o$," -out ")+6):IF INSTR(o$," ") THEN o$=LEFT$(o$,INSTR(o$," ")-1)
110 Q%=OPENOUT(o$)
120 IF skip% THEN xrc%=0:xfw%=0:xex%=0 ELSE SYS "OS_SWINumberFromString",,"MWC_ReadCounter" TO xrc%:xrc%+=&20000:SYS "OS_SWINumberFromString",,"MWC_FutexWait" TO xfw%:xfw%+=&20000:SYS "OS_SWINumberFromString",,"MWC_ThreadExit" TO xex%:xex%+=&20000
130 DIM code% 256, blk% 64, stk% 8192
140 FOR pass%=0 TO 2 STEP 2
150 P%=code%
160 [OPT pass%
170 .th MOV R4,R0
180 SWI xrc%
190 STR R0,[R4,#0]
200 STR R1,[R4,#4]
210 LDR R2,[R4,#16]
220 ADDS R2,R0,R2
230 ADC R3,R1,#0
240 ADD R0,R4,#20
250 LDR R1,[R0]
260 SWI xfw%
270 STR R0,[R4,#8]
280 SWI xrc%
290 STR R0,[R4,#12]
300 MOV R0,#0
310 SWI xex%
320 ]
330 NEXT
340 IF skip% THEN PROCw("assembled; skipped the run"):CLOSE#Q%:END
350 SYS "MWC_Info" TO ver%,nw%,r2%,,,,,,lvl%
360 SYS "MWC_ReadCounter" TO c0%,c1%,rate%
370 PROCw("MWC version "+STR$ver%+", interface level "+STR$lvl%+", "+STR$nw%+" workers, MWC_Info r2 "+STR$r2%+", counter "+STR$rate%+" Hz")
380 IF lvl%<15 OR rate%<1000000 THEN PROCres("FAIL: needs interface level 15 (MWC_ReadCounter's r2)"):END
390 st%=(stk%+8192) AND NOT 7
400 n%=20:ok%=1:mx=0:sum=0:late%=0
410 FOR i%=1 TO n%
420 t%=TIME:REPEAT UNTIL TIME>=t%+20
430 blk%!0=0:blk%!8=-1:blk%!16=rate% DIV 10:blk%!20=0
440 SYS "MWC_ReadCounter" TO a%
450 SYS "MWC_ThreadCreate",th,blk%,st%,0,0 TO h%
460 REPEAT:SYS "MWC_ThreadInfo",h% TO s%:UNTIL s%>=3
470 SYS "MWC_ThreadFree",h%
480 us=FNd(blk%!0,a%)/rate%*1E6:sum+=us:IF us>mx THEN mx=us
490 IF us>500 THEN late%+=1
500 dl=FNd(blk%!12,blk%!0)/rate%*1000
510 IF blk%!8<>4 OR dl<99 OR dl>110 THEN ok%=0:PROCw("  run "+STR$i%+": result "+STR$(blk%!8)+", waited "+STR$INT(dl)+" ms")
520 NEXT
530 PROCw("thread start on an idle worker: average "+STR$INT(sum/n%)+" us, longest "+STR$INT(mx)+" us, over 500 us "+STR$late%+" of "+STR$n%)
540 IF ok% THEN PROCw("futex wait, deadline 100 ms: "+STR$n%+" runs, all on time (result 4)")
550 IF late%>n% DIV 4 THEN ok%=0
560 IF ok% THEN PROCres("pass: threads start at once on idle workers; deadlines on time") ELSE PROCres("FAIL: see above")
570 END
580 DEF PROCw(s$):IF Q%<>0 THEN BPUT#Q%,s$
585 ENDPROC
590 DEF PROCres(s$):PROCw(s$):IF Q%<>0 THEN CLOSE#Q%:Q%=0
592 SYS "OS_SetVarVal","MWC$Test19aRes",s$,LEN s$,0,4:ENDPROC
595 DEF FNd(x%,y%):LOCAL d:d=x%:d=d-y%:IF d<-2^31 THEN d+=2^32
597 IF d>2^31 THEN d-=2^32
598 =d
600 DEF FNenv:LOCAL a$:SYS "OS_GetEnv" TO a$:=a$
