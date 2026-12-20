10 REM MWCTest38: SPSR_svc across interrupts while worker threads make SWIs.
11 REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
20 REM Code in SVC mode with IRQs on sets SPSR_svc, spins, reads it back
30 REM (kernel Docs/32bit asks such code to keep IRQs off: interrupt code
40 REM that calls a SWI overwrites SPSR_svc). MWC's doorbell interrupts call
50 REM OS_AddCallBack; from build 89 they keep SPSR_svc. Counts changes with
60 REM no threads and with threads. -out <file> [-rounds n] [-calls n]
65 REM (In bursts of 2,000 rounds, back in user mode between them for a SWI.)
70 Q%=0
80 ON ERROR ON ERROR OFF:PROCres("FAIL: error "+REPORT$+" at line "+STR$ERL):END
100 e$=FNenv:o$=FNarg(e$,"-out"):R%=VAL FNarg(e$,"-rounds"):IF R%<=0 THEN R%=2000000
105 N%=VAL FNarg(e$,"-calls"):IF N%<=0 THEN N%=200000
110 Q%=OPENOUT(o$)
120 xmt%=FNs("OS_ReadMonotonicTime"):xex%=FNs("MWC_ThreadExit")
130 nt%=3:DIM code% 1024, blk% 64, pb% 64*nt%, stk% 8192*(nt%+1), h%(nt%)
140 FOR pass%=0 TO 2 STEP 2
150 P%=code%
160 [OPT pass%
170 .th MOV R4,R0
180 .lp LDR R1,[R4,#8]:ADD R1,R1,#1:STR R1,[R4,#8]:LDR R2,[R4,#4]:CMP R1,R2:BHI done
190 SWI xmt%
200 B lp
210 .done MOV R0,#0:SWI xex%
220 .spsr STMFD R13!,{R0-R12,R14}
230 MOV R12,R0:MOV R0,#0:STR R0,[R12,#4]:LDR R6,[R12,#0]
240 .ol SWI &20016:MOV R5,#2000
250 MRS R0,CPSR:BIC R0,R0,#&80:MSR CPSR_c,R0
260 .sl LDR R1,[R12,#8]:MSR SPSR_cxsf,R1
270 MOV R2,R2:MOV R2,R2:MOV R2,R2:MOV R2,R2:MOV R2,R2:MOV R2,R2:MOV R2,R2:MOV R2,R2
280 MOV R2,R2:MOV R2,R2:MOV R2,R2:MOV R2,R2:MOV R2,R2:MOV R2,R2:MOV R2,R2:MOV R2,R2
290 MRS R3,SPSR:CMP R3,R1:LDRNE R0,[R12,#4]:ADDNE R0,R0,#1:STRNE R0,[R12,#4]:STRNE R3,[R12,#12]
300 SUBS R5,R5,#1:BNE sl
310 MSR CPSR_c,#&10:SWI xmt%:SUBS R6,R6,#2000:BHI ol
320 LDMFD R13!,{R0-R12,PC}
330 ]
340 NEXT
350 blk%!8=&10000010+&60000000:REM a user PSR with Z and C set
360 PROCw("MWCTest38: SPSR_svc set in SVC mode with IRQs on, read back after 16 instructions; "+STR$R%+" rounds")
370 blk%!0=R%:A%=blk%:CALL spsr:PROCw("no threads: SPSR_svc changed "+STR$blk%!4+" times")
380 FOR i%=1 TO nt%:b%=pb%+64*(i%-1):FOR k%=0 TO 60 STEP 4:b%!k%=0:NEXT:b%!4=N%
390 SYS "MWC_ThreadCreate",th,b%,(stk%+8192*i%) AND NOT 7,0,0 TO h%(i%):NEXT
400 blk%!0=R%:A%=blk%:CALL spsr:c%=blk%!4
410 s%=0:FOR i%=1 TO nt%:b%=pb%+64*(i%-1):s%+=b%!8:NEXT
420 PROCw("with "+STR$nt%+" threads making SWIs ("+STR$s%+" calls meanwhile): SPSR_svc changed "+STR$c%+" times"+FNlast(c%))
430 t0%=TIME:REPEAT:d%=0:FOR i%=1 TO nt%:SYS "MWC_ThreadInfo",h%(i%) TO st%:IF st%>=3 AND st%<=5 THEN d%+=1
440 NEXT:UNTIL d%=nt% OR TIME-t0%>3000
450 FOR i%=1 TO nt%:SYS "XMWC_ThreadFree",h%(i%):NEXT
460 SYS "MWC_Info" TO ,,,,,,,,lv%
470 IF c%=0 THEN PROCres("PASS: SPSR_svc kept while threads' SWIs were served") ELSE PROCres("FAIL: SPSR_svc changed "+STR$c%+" times")
480 END
490 DEF FNlast(c%):IF c%=0 THEN =""
500 ="; last seen &"+STR$~blk%!12+", set &"+STR$~blk%!8
510 DEF PROCw(s$):IF Q%<>0 THEN BPUT#Q%,s$
520 ENDPROC
530 DEF PROCres(s$):PROCw(s$):IF Q%<>0 THEN CLOSE#Q%:Q%=0
540 SYS "OS_SetVarVal","MWC$Test38Res",s$,LEN s$,0,4:ENDPROC
550 DEF FNenv:LOCAL a$:SYS "OS_GetEnv" TO a$:=a$
560 DEF FNs(n$):LOCAL n%:SYS "OS_SWINumberFromString",,n$ TO n%:=n%+&20000
570 DEF FNarg(e$,k$):LOCAL i%:i%=INSTR(e$," "+k$+" "):IF i%=0 THEN =""
580 e$=MID$(e$,i%+LEN k$+2):IF INSTR(e$," ") THEN e$=LEFT$(e$,INSTR(e$," ")-1)
590 =e$
