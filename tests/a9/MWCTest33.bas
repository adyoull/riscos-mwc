10 REM MWCTest33: core 0's registers while threads' SWIs are served.
11 REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
20 REM Core 0 runs a Thumb loop with no SWIs, holding set values in r0-r12
30 REM and lr and checking them every round (and every 16th round
40 REM reading the counter with MRRC: trapped and emulated on the ARMX6),
50 REM while 6 threads on the workers make forwarded SWIs (served on core 0
60 REM from interrupts and callbacks), checking their own r4-r11 and sp.
70 REM -out <file> [-rounds n] [-calls n]; needs -wimpslot 1000K.
75 Q%=0
80 ON ERROR ON ERROR OFF:PROCres("FAIL: error "+REPORT$+" at line "+STR$ERL):END
100 e$=FNenv:o$=FNarg(e$,"-out"):R%=VAL FNarg(e$,"-rounds"):IF R%<=0 THEN R%=60000000
105 N%=VAL FNarg(e$,"-calls"):IF N%<=0 THEN N%=100000
110 Q%=OPENOUT(o$)
120 xmt%=FNs("OS_ReadMonotonicTime"):xex%=FNs("MWC_ThreadExit")
130 nt%=6:DIM code% 1024, c0% 1024, blk% 128, pb% 128*nt%, stk% 8192*nt%, h%(nt%)
135 RESTORE 900:FOR i%=0 TO 80:READ w%:c0%!(i%*4)=w%:NEXT
136 SYS "OS_SynchroniseCodeAreas",1,c0%,c0%+320
140 FOR pass%=0 TO 2 STEP 2
150 P%=code%
160 [OPT pass%
170 .th SUB R13,R13,#8:STR R0,[R13]:STR R13,[R0,#28]
180 ADD R1,R0,#32:LDMIA R1,{R4-R11}
190 .lp LDR R0,[R13]:LDR R1,[R0,#8]:ADD R1,R1,#1:STR R1,[R0,#8]:LDR R2,[R0,#24]:CMP R1,R2:BHI done
200 SWI xmt%
210 BL check
220 B lp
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
430 ADD R0,R12,#32:LDMIA R0,{R4-R11}:LDR R13,[R12,#28]
440 MOV PC,R14
450 .done MOV R0,#0:SWI xex%
460 ]
470 NEXT
480 SYS "MWC_Info" TO ,nw%
490 PROCw("workers "+STR$nw%+", "+STR$nt%+" threads x "+STR$N%+" calls; core 0 "+STR$R%+" rounds; core 0 code at &"+STR$~c0%)
510 FOR i%=0 TO nt%-1:b%=pb%+128*i%:FOR k%=0 TO 124 STEP 4:b%!k%=0:NEXT
520 b%!0=i%:b%!24=N%
530 FOR r%=4 TO 11:b%!(32+4*(r%-4))=&5A000000+(i%+1)*&10000+r%*&100+r%:NEXT
540 NEXT
550 FOR k%=0 TO 124 STEP 4:blk%!k%=0:NEXT:blk%!0=R%
555 FOR r%=1 TO 13:blk%!(4*r%)=&C3000000+r%*&10101:NEXT
560 t0%=TIME
565 FOR i%=1 TO nt%:SYS "MWC_ThreadCreate",th,pb%+128*(i%-1),(stk%+8192*i%) AND NOT 7,0,0 TO h%(i%):NEXT
570 A%=blk%:CALL c0%
575 t1%=TIME-t0%:s%=0:FOR i%=1 TO nt%:b%=pb%+128*(i%-1):s%+=b%!8:NEXT
580 REPEAT:d%=0:FOR i%=1 TO nt%:SYS "MWC_ThreadInfo",h%(i%) TO s1%:IF s1%>=3 THEN d%+=1
585 NEXT:UNTIL d%=nt% OR TIME-t0%>12000
590 t%=TIME-t0%:bad%=0
592 PROCw("core 0: "+STR$t1%+" cs, threads' calls meanwhile "+STR$s%+", counter reads "+STR$blk%!68+", bad "+STR$blk%!56)
594 IF blk%!56 THEN PROCw("  last bad: "+FNrn(blk%!60))
595 IF blk%!0<>0 THEN PROCw("  core 0 stopped early: "+STR$blk%!0+" rounds left"):bad%+=1
596 IF blk%!56 THEN bad%+=1
600 FOR i%=1 TO nt%:b%=pb%+128*(i%-1):SYS "MWC_ThreadInfo",h%(i%) TO s1%
610 PROCw("thread "+STR$i%+": state "+STR$s1%+", calls "+STR$(b%!8-1)+", bad "+STR$b%!12+" (last r"+STR$b%!16+")")
630 IF b%!12<>0 OR s1%<>3 OR b%!8-1<>N% THEN bad%+=1
640 SYS "MWC_ThreadFree",h%(i%)
650 NEXT
660 PROCw("time "+STR$t%+" cs")
670 IF bad%=0 THEN PROCres("PASS: core 0's registers kept while threads' SWIs were served") ELSE PROCres("FAIL: "+STR$bad%+" wrong")
680 END
690 DEF PROCw(s$):IF Q%<>0 THEN BPUT#Q%,s$
700 ENDPROC
710 DEF PROCres(s$):PROCw(s$):IF Q%<>0 THEN CLOSE#Q%:Q%=0
720 SYS "OS_SetVarVal","MWC$Test33Res",s$,LEN s$,0,4:ENDPROC
730 DEF FNenv:LOCAL a$:SYS "OS_GetEnv" TO a$:=a$
740 DEF FNs(n$):LOCAL n%:SYS "OS_SWINumberFromString",,n$ TO n%:=n%+&20000
750 DEF FNarg(e$,k$):LOCAL i%:i%=INSTR(e$," "+k$+" "):IF i%=0 THEN =""
760 e$=MID$(e$,i%+LEN k$+2):IF INSTR(e$," ") THEN e$=LEFT$(e$,INSTR(e$," ")-1)
770 =e$
780 DEF FNrn(n%):IF n%=14 THEN ="lr"
790 IF n%>=16 THEN ="s"+STR$(n%-16)
800 ="r"+STR$n%
900 DATA &E92D5FFF,&E580D068,&E28FC009,&E12FFF1C,&E8BD5FFF,&E12FFF1E,&468E6B41,&104F100
910 DATA &1FFEE891,&C004F8D0,&BF1C4561,&C01F04F,&F876F000,&C008F8D0,&BF1C4562,&C02F04F
920 DATA &F86EF000,&C00CF8D0,&BF1C4563,&C03F04F,&F866F000,&C010F8D0,&BF1C4564,&C04F04F
930 DATA &F85EF000,&C014F8D0,&BF1C4565,&C05F04F,&F856F000,&C018F8D0,&BF1C4566,&C06F04F
940 DATA &F84EF000,&C01CF8D0,&BF1C4567,&C07F04F,&F846F000,&C020F8D0,&BF1C45E0,&C08F04F
950 DATA &F83EF000,&C024F8D0,&BF1C45E1,&C09F04F,&F836F000,&C028F8D0,&BF1C45E2,&C0AF04F
960 DATA &F82EF000,&C02CF8D0,&BF1C45E3,&C0BF04F,&F826F000,&C034F8D0,&BF1C45E6,&C0EF04F
970 DATA &F81EF000,&C030F8D0,&458C6B01,&F04FBF1C,&F0000C0C,&6801F815,&60013901,&F011D00B
980 DATA &D1060F0F,&1F1EEC5C,&31016C41,&F8D06441,&6841C030,&6E81E786,&F2AF468D,&4708110C
990 DATA &C03CF8C0,&C038F8D0,&C01F11C,&C038F8C0,&6B41B402,&BC02468E,&C04F100,&1FFEE89C
1000 DATA &BF00E770
