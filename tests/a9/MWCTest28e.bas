10 REM MWCTest28e: core 0's lost time. A user-mode loop reads the cycle
11 REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
20 REM counter back to back; gaps over 256 cycles are counted (number,
30 REM total, longest). Also the plain SUBS/BNE loop. -out <file>.
75 Q%=0
80 ON ERROR ON ERROR OFF:PROCres("FAIL: error "+REPORT$+" at line "+STR$ERL):END
100 o$=FNenv:o$=MID$(o$,INSTR(o$," -out ")+6):IF INSTR(o$," ") THEN o$=LEFT$(o$,INSTR(o$," ")-1)
110 Q%=OPENOUT(o$)
130 DIM code% 512, res% 64
140 FOR pass%=0 TO 2 STEP 2
150 P%=code%
160 [OPT pass%
170 .spin MOV R0,#&40000000
180 .l1 SUBS R0,R0,#1
190 BNE l1
200 MOV PC,R14
210 .pset SWI &16:MRC CP15,0,R1,C9,C12,0:ORR R1,R1,#1:BIC R1,R1,#8:MCR CP15,0,R1,C9,C12,0
220 MOV R1,#&80000000:MCR CP15,0,R1,C9,C12,1:MOV R1,#1:MCR CP15,0,R1,C9,C14,0:MSR CPSR_c,#&10:MOV PC,R14
230 .gaps STMFD R13!,{R4-R11,R14}:MOV R11,R0:MOV R4,#&4000000:MOV R6,#0:MOV R7,#0:MOV R8,#0
240 MRC CP15,0,R3,C9,C13,0:MOV R9,R3
250 .g1 MRC CP15,0,R1,C9,C13,0:SUB R2,R1,R3:MOV R3,R1:CMP R2,#256:BLO g2
260 ADD R6,R6,#1:ADD R7,R7,R2:CMP R2,R8:MOVHI R8,R2
270 .g2 SUBS R4,R4,#1:BNE g1
280 SUB R9,R3,R9:STMIA R11,{R6-R9}:LDMFD R13!,{R4-R11,PC}
350 ]
360 NEXT
380 m$="MWC not loaded":SYS "XOS_SWINumberFromString",,"MWC_Info" TO ;f%:IF (f% AND 1)=0 THEN m$="MWC loaded"
390 PROCw(m$)
395 CALL pset
400 FOR r%=1 TO 3
410 t%=TIME:A%=res%:CALL gaps:a%=TIME-t%
420 PROCw("  gaps: "+STR$a%+" cs, cycles "+STR$FNu(res%!12)+" ("+STR$(INT(FNu(res%!12)/2^26*100)/100)+" a read), gaps "+STR$res%!0+" totalling "+STR$FNu(res%!4)+" cycles ("+STR$(INT(FNu(res%!4)/FNu(res%!12)*1000)/10)+"%), longest "+STR$res%!8)
430 t%=TIME:CALL spin:b%=TIME-t%:PROCw("  loop "+STR$b%+" cs")
440 NEXT
450 PROCres("done")
460 END
630 DEF PROCw(s$):IF Q%<>0 THEN BPUT#Q%,s$
640 ENDPROC
650 DEF PROCres(s$):PROCw(s$):IF Q%<>0 THEN CLOSE#Q%:Q%=0
660 SYS "OS_SetVarVal","MWC$Test28Res",s$,LEN s$,0,4:ENDPROC
690 DEF FNu(v):IF v<0 THEN v+=2^32
695 =v
700 DEF FNenv:LOCAL a$:SYS "OS_GetEnv" TO a$:=a$
