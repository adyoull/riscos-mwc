10 REM MWCTest19b: where a thread start's time goes. For idle workers
11 REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
20 REM (20 cs gap) and warm ones (back to back): the MWC_ThreadCreate SWI on
30 REM core 0, then its return to the thread's first instruction (a worker
40 REM waking). Also what one MWC_ReadCounter costs. Output: -out <file>.
75 Q%=0
80 ON ERROR ON ERROR OFF:PROCres("FAIL: error "+REPORT$+" at line "+STR$ERL):END
100 o$=FNenv:o$=MID$(o$,INSTR(o$," -out ")+6):IF INSTR(o$," ") THEN o$=LEFT$(o$,INSTR(o$," ")-1)
110 Q%=OPENOUT(o$)
120 SYS "OS_SWINumberFromString",,"MWC_ReadCounter" TO xrc%:xrc%+=&20000:SYS "OS_SWINumberFromString",,"MWC_ThreadExit" TO xex%:xex%+=&20000
130 DIM code% 256, blk% 64, stk% 8192
140 FOR pass%=0 TO 2 STEP 2
150 P%=code%
160 [OPT pass%
170 .th MOV R4,R0
180 SWI xrc%
190 STR R0,[R4,#0]
200 MOV R0,#0
210 SWI xex%
220 ]
230 NEXT
240 SYS "MWC_ReadCounter" TO c0%,c1%,rate%
250 PROCw("counter "+STR$rate%+" Hz")
260 SYS "MWC_ReadCounter" TO a%:FOR i%=1 TO 1000:SYS "MWC_ReadCounter":NEXT:SYS "MWC_ReadCounter" TO b%
270 PROCw("1000 MWC_ReadCounter from BASIC: "+STR$INT(FNd(b%,a%)/rate%*1E6)+" us")
280 st%=(stk%+8192) AND NOT 7:n%=20
290 FOR mode%=0 TO 1
300 sumc=0:sums=0:mxs=0:mxc=0
310 FOR i%=1 TO n%
320 IF mode%=0 THEN t%=TIME:REPEAT UNTIL TIME>=t%+20
330 blk%!0=0
340 SYS "MWC_ReadCounter" TO a%
350 SYS "MWC_ThreadCreate",th,blk%,st%,0,0 TO h%
360 SYS "MWC_ReadCounter" TO b%
370 REPEAT:SYS "MWC_ThreadInfo",h% TO s%:UNTIL s%>=3
380 SYS "MWC_ThreadFree",h%
390 c=FNd(b%,a%)/rate%*1E6:s=FNd(blk%!0,b%)/rate%*1E6
400 sumc+=c:sums+=s:IF s>mxs THEN mxs=s
410 IF c>mxc THEN mxc=c
420 NEXT
430 IF mode%=0 THEN m$="idle workers (20 cs gap)" ELSE m$="warm workers (back to back)"
440 PROCw(m$+": create SWI average "+STR$INT(sumc/n%)+" us (longest "+STR$INT(mxc)+"), then to the thread running average "+STR$INT(sums/n%)+" us (longest "+STR$INT(mxs)+")")
450 NEXT
460 PROCres("done")
470 END
580 DEF PROCw(s$):IF Q%<>0 THEN BPUT#Q%,s$
585 ENDPROC
590 DEF PROCres(s$):PROCw(s$):IF Q%<>0 THEN CLOSE#Q%:Q%=0
592 SYS "OS_SetVarVal","MWC$Test19bRes",s$,LEN s$,0,4:ENDPROC
595 DEF FNd(x%,y%):LOCAL d:d=x%:d=d-y%:IF d<-2^31 THEN d+=2^32
597 IF d>2^31 THEN d-=2^32
598 =d
600 DEF FNenv:LOCAL a$:SYS "OS_GetEnv" TO a$:=a$
