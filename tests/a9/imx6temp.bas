10 REM read the i.MX6's die temperature (TEMPMON, with the factory calibration in OCOTP ANA1)
11 REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
20 SYS "OS_Memory",13,&20C8000,&1000 TO ,,,ana%
30 SYS "OS_Memory",13,&21BC000,&1000 TO ,,,ot%
40 DIM c% 256,b% 32:FOR pass%=0 TO 2 STEP 2:P%=c%
50 [OPT pass%
60 SWI &16
70 LDR R2,[R1,#&4E0]:STR R2,[R0,#0]
80 LDR R2,[R3,#&180]:STR R2,[R0,#4]
90 MOV R2,#1:STR R2,[R3,#&188]
100 MOV R2,#2:STR R2,[R3,#&184]
110 MOV R4,#&100000
120 .wt LDR R2,[R3,#&180]:TST R2,#4:BNE dn:SUBS R4,R4,#1:BNE wt
130 .dn STR R2,[R0,#8]:STR R4,[R0,#12]
140 MOV R2,#2:STR R2,[R3,#&188]
150 LDR R2,[R0,#4]:TST R2,#1:MOVNE R2,#1:STRNE R2,[R3,#&184]
160 MSR CPSR_c,#&10
170 MOV PC,R14
180 ]:NEXT
190 A%=b%:B%=ot%:D%=ana%:CALL c%
200 a1%=b%!0:n1%=a1%>>>20:n2%=(a1%>>>8) AND &FFF:th%=a1% AND &FF
210 cnt%=(b%!8>>>8) AND &FFF
220 IF n1%<>n2% THEN t=th%-(cnt%-n2%)*(th%-25)/(n1%-n2%) ELSE t=-999
230 o%=OPENOUT("SCSI::HardDisc4.$.mwct.tmpo")
240 BPUT#o%,"ANA1 &"+STR$~a1%+" (room count "+STR$n1%+", hot count "+STR$n2%+" at "+STR$th%+" C); TEMPSENSE0 before &"+STR$~b%!4+", after &"+STR$~b%!8+" (count "+STR$cnt%+", finished "+STR$((b%!8>>2) AND 1)+") -> "+STR$(INT(t*10)/10)+" C"
250 CLOSE#o%
