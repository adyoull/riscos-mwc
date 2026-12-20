10 REM MWCTest30: a thread fault's registers in *MWCInfo (b86). The thread
11 REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
20 REM sets r0-r11 to &A0..&AB and reads address 4: a data abort.
75 Q%=0
80 ON ERROR ON ERROR OFF:PROCres("FAIL: error "+REPORT$+" at line "+STR$ERL):END
100 o$=FNenv:o$=MID$(o$,INSTR(o$," -out ")+6):IF INSTR(o$," ") THEN o$=LEFT$(o$,INSTR(o$," ")-1)
110 Q%=OPENOUT(o$)
130 DIM code% 256, stk% 8192
140 FOR pass%=0 TO 2 STEP 2
150 P%=code%
160 [OPT pass%
170 .th MOV R0,#&A0:MOV R1,#&A1:MOV R2,#&A2:MOV R3,#&A3:MOV R4,#&A4:MOV R5,#&A5
180 MOV R6,#&A6:MOV R7,#&A7:MOV R8,#&A8:MOV R9,#&A9:MOV R10,#&AA:MOV R11,#&AB
190 MOV R12,#4:LDR R12,[R12]
200 ]
210 NEXT
220 SYS "MWC_ThreadCreate",th,0,(stk%+8192) AND NOT 7,0,0 TO h%
230 t%=TIME+100:REPEAT:SYS "MWC_ThreadInfo",h% TO s%:UNTIL s%>=3 OR TIME>t%
240 PROCw("thread state "+STR$s%+", code at &"+STR$~code%)
250 SYS "MWC_ThreadFree",h%
260 PROCres("done")
270 END
630 DEF PROCw(s$):IF Q%<>0 THEN BPUT#Q%,s$
640 ENDPROC
650 DEF PROCres(s$):PROCw(s$):IF Q%<>0 THEN CLOSE#Q%:Q%=0
660 SYS "OS_SetVarVal","MWC$Test30Res",s$,LEN s$,0,4:ENDPROC
700 DEF FNenv:LOCAL a$:SYS "OS_GetEnv" TO a$:=a$
