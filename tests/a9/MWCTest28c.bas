10 REM MWCTest28 (c0c, cycles too): core 0 on its own, with and without MWC loaded. (1) a
11 REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
20 REM loop of 2^30 SUBS/BNE, (2) copying 1 MB 200 times (LDM/STM), timed
30 REM with the centisecond clock; three times each. Output: -out <file>.
75 Q%=0
80 ON ERROR ON ERROR OFF:PROCres("FAIL: error "+REPORT$+" at line "+STR$ERL):END
100 o$=FNenv:o$=MID$(o$,INSTR(o$," -out ")+6):IF INSTR(o$," ") THEN o$=LEFT$(o$,INSTR(o$," ")-1)
110 Q%=OPENOUT(o$)
130 DIM code% 256, src% &100020, dst% &100020
140 FOR pass%=0 TO 2 STEP 2
150 P%=code%
160 [OPT pass%
170 .spin MOV R0,#&40000000
180 .l1 SUBS R0,R0,#1
190 BNE l1
200 MOV PC,R14
210 .copy STMFD R13!,{R4-R11,R14}
220 MOV R12,#200
230 .c0 LDR R0,s1
240 LDR R1,d1
250 MOV R2,#&100000
260 .c1 LDMIA R0!,{R3-R10}
270 STMIA R1!,{R3-R10}
280 SUBS R2,R2,#32
290 BNE c1
300 SUBS R12,R12,#1
310 BNE c0
320 LDMFD R13!,{R4-R11,PC}
322 .cyc SWI &16
323 MRC CP15,0,R0,C9,C12,0
324 ORR R0,R0,#1
325 BIC R0,R0,#8
326 MCR CP15,0,R0,C9,C12,0
327 MOV R0,#&80000000
328 MCR CP15,0,R0,C9,C12,1
329 MRC CP15,0,R0,C9,C13,0:MSR CPSR_c,#&10:MOV PC,R14
330 .s1 EQUD 0
340 .d1 EQUD 0
350 ]
360 NEXT
370 !s1=(src%+31) AND NOT 31:!d1=(dst%+31) AND NOT 31
380 m$="MWC not loaded":SYS "XOS_SWINumberFromString",,"MWC_Info" TO ;f%:IF (f% AND 1)=0 THEN m$="MWC loaded"
390 PROCw(m$)
400 FOR r%=1 TO 3
405 x%=USR cyc
410 t%=TIME:k%=USR cyc:CALL spin:k2%=USR cyc:a%=TIME-t%
415 d=k2%-k%:IF d<0 THEN d+=2^32
420 t%=TIME:CALL copy:b%=TIME-t%
430 PROCw("  loop "+STR$a%+" cs ("+STR$INT(2^30/a%/1E4)+" M/s, "+STR$INT(d/a%/1E4)+" MHz, "+STR$(INT(d/2^30*1000)/1000)+" cycles/pass); copy 200 MB "+STR$b%+" cs ("+STR$INT(20000/b%)+" MB/s)")
440 NEXT
450 PROCres("done")
460 END
630 DEF PROCw(s$):IF Q%<>0 THEN BPUT#Q%,s$
640 ENDPROC
650 DEF PROCres(s$):PROCw(s$):IF Q%<>0 THEN CLOSE#Q%:Q%=0
660 SYS "OS_SetVarVal","MWC$Test28Res",s$,LEN s$,0,4:ENDPROC
700 DEF FNenv:LOCAL a$:SYS "OS_GetEnv" TO a$:=a$
