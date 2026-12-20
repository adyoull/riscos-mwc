10 REM MWCTest31: futex wait/wake stress, checking callee-saved registers.
11 REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
20 REM 6 threads (2 a worker): each, N times (every 4th round: bumps a
30 REM shared word and wakes one waiter), then waits on the word with a 200 us deadline. After
40 REM every SWI it checks r4-r11 and sp hold what they did. Core 0 wakes
50 REM too while it waits. -out <file>; needs -wimpslot 1000K.
75 Q%=0
80 ON ERROR ON ERROR OFF:PROCres("FAIL: error "+REPORT$+" at line "+STR$ERL):END
100 o$=FNenv:o$=MID$(o$,INSTR(o$," -out ")+6):IF INSTR(o$," ") THEN o$=LEFT$(o$,INSTR(o$," ")-1)
110 Q%=OPENOUT(o$)
125 xfw%=FNs("MWC_FutexWait"):xfk%=FNs("MWC_FutexWake"):xrc%=FNs("MWC_ReadCounter"):xex%=FNs("MWC_ThreadExit")
130 nt%=6:N%=200000:DIM code% 1024, sh% 64, pb% 128*nt%, stk% 8192*nt%, h%(nt%)
140 FOR pass%=0 TO 2 STEP 2
150 P%=code%
160 [OPT pass%
170 .th SUB R13,R13,#8:STR R0,[R13]:STR R13,[R0,#28]
180 ADD R1,R0,#32:LDMIA R1,{R4-R11}
190 .lp LDR R0,[R13]:LDR R1,[R0,#8]:ADD R1,R1,#1:STR R1,[R0,#8]:LDR R2,[R0,#24]:CMP R1,R2:BHI done
195 TST R1,#3:BNE nw
200 LDR R12,[R0,#20]
210 LDR R1,[R12]:ADD R1,R1,#1:STR R1,[R12]
220 MOV R0,R12:MOV R1,#1:SWI xfk%
230 BL check
240 .nw SWI xrc%
250 LDR R12,[R13]:LDR R2,[R12,#4]:ADDS R2,R0,R2:ADC R3,R1,#0
260 LDR R0,[R12,#20]:LDR R1,[R0]:SWI xfw%
270 LDR R12,[R13]:CMP R0,#4:LDREQ R1,[R12,#64]:ADDEQ R1,R1,#1:STREQ R1,[R12,#64]
280 CMP R0,#0:LDREQ R1,[R12,#68]:ADDEQ R1,R1,#1:STREQ R1,[R12,#68]
290 BL check
300 B lp
310 .check LDR R12,[R13]:LDR R0,[R12,#28]:CMP R13,R0:MOVNE R1,#13:BNE bad
320 LDR R0,[R12,#32]:CMP R4,R0:MOVNE R1,#4:BNE bad
330 LDR R0,[R12,#36]:CMP R5,R0:MOVNE R1,#5:BNE bad
340 LDR R0,[R12,#40]:CMP R6,R0:MOVNE R1,#6:BNE bad
350 LDR R0,[R12,#44]:CMP R7,R0:MOVNE R1,#7:BNE bad
360 LDR R0,[R12,#48]:CMP R8,R0:MOVNE R1,#8:BNE bad
370 LDR R0,[R12,#52]:CMP R9,R0:MOVNE R1,#9:BNE bad
380 LDR R0,[R12,#56]:CMP R10,R0:MOVNE R1,#10:BNE bad
390 LDR R0,[R12,#60]:CMP R11,R0:MOVNE R1,#11:BNE bad
400 MOV PC,R14
410 .bad STR R1,[R12,#16]:LDR R0,[R12,#12]:ADD R0,R0,#1:STR R0,[R12,#12]
420 ADD R0,R12,#80:STMIA R0,{R4-R11}:STR R13,[R12,#112]
430 ADD R0,R12,#32:LDMIA R0,{R4-R11}:LDR R13,[R12,#28]
440 MOV PC,R14
450 .done MOV R0,#0:SWI xex%
460 ]
470 NEXT
480 SYS "MWC_ReadCounter" TO ,,rate%:SYS "MWC_Info" TO ,nw%
490 PROCw("workers "+STR$nw%+", "+STR$nt%+" threads x "+STR$N%+" rounds")
500 !sh%=0
510 FOR i%=0 TO nt%-1:b%=pb%+128*i%:FOR k%=0 TO 124 STEP 4:b%!k%=0:NEXT
520 b%!0=i%:b%!4=rate%DIV5000:b%!20=sh%:b%!24=N%
530 FOR r%=4 TO 11:b%!(32+4*(r%-4))=&5A000000+(i%+1)*&10000+r%*&100+r%:NEXT
540 NEXT
550 t0%=TIME
560 FOR i%=1 TO nt%:SYS "MWC_ThreadCreate",th,pb%+128*(i%-1),(stk%+8192*i%) AND NOT 7,0,0 TO h%(i%):NEXT
570 c0%=0:REPEAT:SYS "MWC_FutexWake",sh%,1:c0%+=1:d%=0:FOR i%=1 TO nt%:SYS "MWC_ThreadInfo",h%(i%) TO s%:IF s%>=3 THEN d%+=1
580 NEXT:UNTIL d%=nt% OR TIME-t0%>9000
590 t%=TIME-t0%:bad%=0
600 FOR i%=1 TO nt%:b%=pb%+128*(i%-1):SYS "MWC_ThreadInfo",h%(i%) TO s%
610 PROCw("thread "+STR$i%+": state "+STR$s%+", rounds "+STR$(b%!8-1)+", woken "+STR$b%!68+", deadline "+STR$b%!64+", bad "+STR$b%!12)
620 IF b%!12 THEN PROCw("  last bad: r"+STR$b%!16+"; r4-r11 then &"+STR$~b%!80+" &"+STR$~b%!84+" &"+STR$~b%!88+" &"+STR$~b%!92+" &"+STR$~b%!96+" &"+STR$~b%!100+" &"+STR$~b%!104+" &"+STR$~b%!108+", sp &"+STR$~b%!112)
630 IF b%!12<>0 OR s%<>3 OR b%!8-1<>N% THEN bad%+=1
640 SYS "MWC_ThreadFree",h%(i%)
650 NEXT
660 PROCw("time "+STR$t%+" cs; core 0 wakes "+STR$c0%+"; shared word "+STR$!sh%)
670 IF bad%=0 THEN PROCres("PASS: registers kept through every futex wait and wake") ELSE PROCres("FAIL: "+STR$bad%+" threads wrong")
680 END
690 DEF PROCw(s$):IF Q%<>0 THEN BPUT#Q%,s$
700 ENDPROC
710 DEF PROCres(s$):PROCw(s$):IF Q%<>0 THEN CLOSE#Q%:Q%=0
720 SYS "OS_SetVarVal","MWC$Test31Res",s$,LEN s$,0,4:ENDPROC
730 DEF FNenv:LOCAL a$:SYS "OS_GetEnv" TO a$:=a$
740 DEF FNs(n$):LOCAL n%:SYS "OS_SWINumberFromString",,n$ TO n%:=n%+&20000
