10 Q%=0:skip%=0
11 REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
20 IF INSTR(FNenv,"skip")>0 THEN skip%=1
30 ON ERROR ON ERROR OFF:OSCLI "Set MWCProbe ERR "+REPORT$+" at "+STR$ERL:IF Q%<>0 THEN CLOSE#Q%
40 DIM code% 512, buf% 256
45 o$=FNenv:o$=MID$(o$,INSTR(o$," -out ")+6):IF INSTR(o$," ") THEN o$=LEFT$(o$,INSTR(o$," ")-1)
50 Q%=OPENOUT(o$)
60 FOR pass%=0 TO 2 STEP 2
70 P%=code%
80 [OPT pass%
90 .rd STMFD R13!,{R0-R12,R14}
100 MOV R8,R0
110 SWI "OS_EnterOS"
120 LDR R9,[R1,#&6C]:STR R9,[R8,#0]
130 LDR R6,[R1,#&10]:STR R6,[R8,#4]
140 LDR R6,[R5,#0]:STR R6,[R8,#8]
150 TST R9,#&F00000
160 BEQ nogpt
170 LDR R6,[R2,#0]:STR R6,[R8,#12]
180 LDR R6,[R2,#4]:STR R6,[R8,#16]
190 LDR R6,[R2,#&24]:STR R6,[R8,#20]
200 .nogpt TST R9,#&3000
210 BEQ noep1
220 LDR R6,[R3,#0]:STR R6,[R8,#24]
230 LDR R6,[R3,#8]:STR R6,[R8,#28]
240 LDR R6,[R3,#&C]:STR R6,[R8,#32]
250 .noep1 TST R9,#&C000
260 BEQ noep2
270 LDR R6,[R4,#0]:STR R6,[R8,#36]
280 LDR R6,[R4,#8]:STR R6,[R8,#40]
290 LDR R6,[R4,#&C]:STR R6,[R8,#44]
300 .noep2 MRS R6,CPSR
310 BIC R6,R6,#&1F
320 ORR R6,R6,#&10
330 MSR CPSR_c,R6
340 LDMFD R13!,{R0-R12,PC}
350 ]
360 NEXT
370 ok%=1
380 c%=FNmap(&020C4000,"CCM"):g%=FNmap(&02098000,"GPT"):e1%=FNmap(&020D0000,"EPIT1"):e2%=FNmap(&020D4000,"EPIT2"):an%=FNmap(&020C8000,"ANATOP")
390 IF skip%=1 OR ok%=0 THEN PROCw("skipped the reads"):GOTO 530
400 FOR i%=0 TO 63:buf%!(i%*4)=-1:NEXT
410 A%=buf%:B%=c%:C%=g%:D%=e1%:E%=e2%:F%=an%:CALL rd
420 t%=TIME:REPEAT UNTIL TIME>=t%+20
430 A%=buf%+64:CALL rd
440 N$="CCGR1 CACRR PLLARM GPTcr GPTpr GPTcnt EP1cr EP1lr EP1cnr EP2cr EP2lr EP2cnr"
450 FOR i%=0 TO 11:PROCw(FNword(N$,i%)+" &"+STR$~(buf%!(i%*4))+"  after 20cs &"+STR$~(buf%!(64+i%*4))):NEXT
460 dl=(buf%!84)-(buf%!20):IF dl<0 THEN dl+=2^32
470 PROCw("GPT ticks in 20cs "+STR$dl+" -> Hz about "+STR$(dl*5))
530 CLOSE#Q%:Q%=0
540 OSCLI "Set MWCProbe done"
550 END
560 DEF PROCw(s$):BPUT#Q%,s$:ENDPROC
570 DEF FNmap(p%,n$):LOCAL l%,fl%
580 SYS "XOS_Memory",13,p%,&1000 TO ,,,l%;fl%
590 PROCw("map "+n$+" &"+STR$~p%+" -> &"+STR$~l%+" V="+STR$(fl% AND 1))
600 IF (fl% AND 1)<>0 OR l%=0 THEN ok%=0
610 =l%
620 DEF FNword(s$,k%):WHILE k%>0:s$=MID$(s$,INSTR(s$," ")+1):k%-=1:ENDWHILE:IF INSTR(s$," ") THEN s$=LEFT$(s$,INSTR(s$," ")-1)
630 =s$
640 DEF FNenv:LOCAL a$:SYS "OS_GetEnv" TO a$:=a$
