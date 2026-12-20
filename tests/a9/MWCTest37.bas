10 REM MWCTest37: a Wimp task's MWC threads go on after its Wimp_CloseDown
11 REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
20 REM till they end themselves (as on one core). The task starts 3 threads
30 REM making forwarded SWIs, calls Wimp_CloseDown while they're busy, then
40 REM waits for them: each must finish its calls (state 3), not be ended.
50 REM -out <file> [-calls n]. Run it as a Wimp task (not in a TaskWindow).
60 Q%=0:task%=0
70 ON ERROR ON ERROR OFF:PROCres("FAIL: error "+REPORT$+" at line "+STR$ERL):END
100 e$=FNenv:o$=FNarg(e$,"-out"):N%=VAL FNarg(e$,"-calls"):IF N%<=0 THEN N%=100000
110 Q%=OPENOUT(o$)
120 xmt%=FNs("OS_ReadMonotonicTime"):xex%=FNs("MWC_ThreadExit")
130 nt%=3:DIM code% 512, pb% 64*nt%, stk% 8192*(nt%+1), h%(nt%)
140 FOR pass%=0 TO 2 STEP 2
150 P%=code%
160 [OPT pass%
170 .th MOV R4,R0
180 .lp LDR R1,[R4,#8]:ADD R1,R1,#1:STR R1,[R4,#8]:LDR R2,[R4,#4]:CMP R1,R2:BHI done
190 SWI xmt%
200 B lp
210 .done MOV R0,#0:SWI xex%
220 ]
230 NEXT
240 SYS "Wimp_Initialise",310,&4B534154,"MWCTest37" TO ,task%
250 SYS "MWC_Info" TO ,nw%
260 PROCw("workers "+STR$nw%+", "+STR$nt%+" threads x "+STR$N%+" calls; Wimp task &"+STR$~task%)
270 FOR i%=1 TO nt%:b%=pb%+64*(i%-1):FOR k%=0 TO 60 STEP 4:b%!k%=0:NEXT:b%!4=N%
280 SYS "MWC_ThreadCreate",th,b%,(stk%+8192*i%) AND NOT 7,0,0 TO h%(i%):NEXT
290 t0%=TIME:REPEAT:s%=0:FOR i%=1 TO nt%:b%=pb%+64*(i%-1):s%+=b%!8:NEXT:UNTIL s%>=300 OR TIME-t0%>500
300 SYS "Wimp_CloseDown",task%,&4B534154:task%=0
310 PROCw("Wimp_CloseDown after "+STR$s%+" calls ("+STR$(TIME-t0%)+" cs)")
320 REPEAT:d%=0:FOR i%=1 TO nt%:SYS "MWC_ThreadInfo",h%(i%) TO st%:IF st%>=3 AND st%<=5 THEN d%+=1
330 NEXT:UNTIL d%=nt% OR TIME-t0%>6000
340 bad%=0
350 FOR i%=1 TO nt%:b%=pb%+64*(i%-1):SYS "MWC_ThreadInfo",h%(i%) TO st%
360 PROCw("thread "+STR$i%+": state "+STR$st%+", calls "+STR$(b%!8-1))
370 IF st%<>3 OR b%!8-1<>N% THEN bad%+=1
380 SYS "MWC_ThreadFree",h%(i%)
390 NEXT
400 PROCw("time "+STR$(TIME-t0%)+" cs")
410 IF bad%=0 THEN PROCres("PASS: the threads finished after the task's Wimp_CloseDown") ELSE PROCres("FAIL: "+STR$bad%+" threads ended early or wrong")
420 END
430 DEF PROCw(s$):IF Q%<>0 THEN BPUT#Q%,s$
440 ENDPROC
450 DEF PROCres(s$):PROCw(s$):IF Q%<>0 THEN CLOSE#Q%:Q%=0
460 IF task% THEN SYS "XWimp_CloseDown",task%,&4B534154:task%=0
470 SYS "OS_SetVarVal","MWC$Test37Res",s$,LEN s$,0,4:ENDPROC
480 DEF FNenv:LOCAL a$:SYS "OS_GetEnv" TO a$:=a$
490 DEF FNs(n$):LOCAL n%:SYS "OS_SWINumberFromString",,n$ TO n%:=n%+&20000
500 DEF FNarg(e$,k$):LOCAL i%:i%=INSTR(e$," "+k$+" "):IF i%=0 THEN =""
510 e$=MID$(e$,i%+LEN k$+2):IF INSTR(e$," ") THEN e$=LEFT$(e$,INSTR(e$," ")-1)
520 =e$
