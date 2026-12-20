10 REM MWCTest21a (MWC 0.47b, interface level 15): the counter, on any MWC
11 REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
20 REM build. MWC_ReadCounter gives the rate in r2; MWC_Info's r2 is the same
30 REM rate when user mode can read the counter (Pi), or 0 when it can't
40 REM (Cortex-A9 build). The counter matches MWC's anchor and the OS clock
50 REM (within 2 cs), and a worker thread's MWC_ReadCounter (answered on the
60 REM worker) falls between two of core 0's. Output: -out <file>, MWC$Test21aRes.
70 Q%=0
80 ON ERROR ON ERROR OFF:PROCres("FAIL: error "+REPORT$+" at line "+STR$ERL):END
90 skip%=INSTR(FNenv," skip")>0
100 o$=FNenv:o$=MID$(o$,INSTR(o$," -out ")+6):IF INSTR(o$," ") THEN o$=LEFT$(o$,INSTR(o$," ")-1)
110 Q%=OPENOUT(o$)
120 IF skip% THEN xrc%=0:xex%=0 ELSE SYS "OS_SWINumberFromString",,"MWC_ReadCounter" TO xrc%:xrc%+=&20000:SYS "OS_SWINumberFromString",,"MWC_ThreadExit" TO xex%:xex%+=&20000
130 DIM code% 128, blk% 64, stk% 4096
140 FOR pass%=0 TO 2 STEP 2
150 P%=code%
160 [OPT pass%
170 .th MOV R4,R0
180 SWI xrc%
190 STR R0,[R4,#0]
200 STR R1,[R4,#4]
210 STR R2,[R4,#8]
220 MOV R0,#0
230 SWI xex%
240 ]
250 NEXT
260 IF skip% THEN PROCw("assembled; skipped the run"):CLOSE#Q%:END
270 ok%=1
280 SYS "MWC_Info" TO ver%,nw%,r2%,alo%,ahi%,acs%,,,lvl%
290 SYS "MWC_ReadCounter" TO c0%,c1%,rate%
300 SYS "OS_ReadMonotonicTime" TO now%
310 PROCw("MWC version "+STR$ver%+", interface level "+STR$lvl%+"; MWC_Info r2 "+STR$r2%+"; MWC_ReadCounter rate "+STR$rate%+" Hz")
320 IF lvl%<15 THEN PROCres("FAIL: needs interface level 15"):END
330 IF rate%<1000000 THEN ok%=0:PROCw("  the rate from MWC_ReadCounter is missing")
340 IF r2%<>0 AND r2%<>rate% THEN ok%=0:PROCw("  MWC_Info's r2 is neither 0 nor the rate")
350 IF r2%=0 THEN PROCw("  MWC_Info r2 = 0: user mode can't read the counter (MWC_ReadCounter it is)") ELSE PROCw("  MWC_Info r2 = the rate: user mode may read the counter")
360 el=(FNu(c1%)*2^32+FNu(c0%)-FNu(ahi%)*2^32-FNu(alo%))/rate%*100
370 os=now%-acs%
380 PROCw("since MWC's anchor: counter "+STR$INT(el)+" cs, OS clock "+STR$os+" cs")
390 IF ABS(el-os)>2 THEN ok%=0:PROCw("  they differ by more than 2 cs")
400 st%=(stk%+4096) AND NOT 7
410 bad%=0
420 FOR i%=1 TO 20
430 SYS "MWC_ReadCounter" TO a0%,a1%
440 SYS "MWC_ThreadCreate",th,blk%,st%,0,0 TO h%
450 REPEAT:SYS "MWC_ThreadInfo",h% TO s%:UNTIL s%>=3
460 SYS "MWC_ThreadFree",h%
470 SYS "MWC_ReadCounter" TO b0%,b1%
480 a=FNu(a1%)*2^32+FNu(a0%):b=FNu(b1%)*2^32+FNu(b0%):w=FNu(blk%!4)*2^32+FNu(blk%!0)
490 IF w<a OR w>b OR blk%!8<>rate% THEN bad%+=1
500 NEXT
510 PROCw("a worker thread's MWC_ReadCounter, 20 times: between core 0's "+STR$(20-bad%)+", outside or a wrong rate "+STR$bad%)
520 IF bad% THEN ok%=0
530 IF ok% THEN PROCres("pass: the counter and its rate, on core 0 and a worker") ELSE PROCres("FAIL: see above")
540 END
580 DEF PROCw(s$):IF Q%<>0 THEN BPUT#Q%,s$
585 ENDPROC
590 DEF PROCres(s$):PROCw(s$):IF Q%<>0 THEN CLOSE#Q%:Q%=0
592 SYS "OS_SetVarVal","MWC$Test21aRes",s$,LEN s$,0,4:ENDPROC
595 DEF FNu(x%):IF x%<0 THEN =x%+2^32 ELSE =x%
600 DEF FNenv:LOCAL a$:SYS "OS_GetEnv" TO a$:=a$
