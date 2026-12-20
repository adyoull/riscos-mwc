10 REM MWCTest22a (MWC 0.47b): MWC_CacheOp clean reaches RAM, on core 0 and
11 REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
20 REM from a worker thread. A page of application memory is written through
30 REM the caches, cleaned with MWC_CacheOp 1, then read through an uncached
40 REM mapping of the same physical page (OS_Memory 13), which sees RAM only.
50 REM On a Cortex-A9 with an L2C-310 (ARMX6) that needs the outer cache cleaned
60 REM too (b65). Output: -out <file>, MWC$Test22aRes.
70 Q%=0
80 ON ERROR ON ERROR OFF:PROCres("FAIL: error "+REPORT$+" at line "+STR$ERL):END
90 skip%=INSTR(FNenv," skip")>0
100 o$=FNenv:o$=MID$(o$,INSTR(o$," -out ")+6):IF INSTR(o$," ") THEN o$=LEFT$(o$,INSTR(o$," ")-1)
110 Q%=OPENOUT(o$)
120 IF skip% THEN xco%=0:xex%=0 ELSE SYS "OS_SWINumberFromString",,"MWC_CacheOp" TO xco%:xco%+=&20000:SYS "OS_SWINumberFromString",,"MWC_ThreadExit" TO xex%:xex%+=&20000
130 DIM code% 256, blk% 64, stk% 4096, buf% 8192, pb% 16, chk% 256
140 pg%=(buf%+4095) AND NOT 4095
150 FOR pass%=0 TO 2 STEP 2
160 P%=code%
170 [OPT pass%
180 .rdu STMFD R13!,{R0-R4,R14}
190 SWI "OS_EnterOS"
200 .rl LDR R3,[R1],#4
210 STR R3,[R0],#4
220 SUBS R2,R2,#4
230 BGT rl
240 MRS R3,CPSR
250 BIC R3,R3,#&1F
260 ORR R3,R3,#&10
270 MSR CPSR_c,R3
280 LDMFD R13!,{R0-R4,PC}
290 .th MOV R4,R0
300 LDR R5,[R4,#0]
310 LDR R6,[R4,#4]
315 LDR R8,[R4,#12]
320 MOV R7,#0
330 .tl STR R6,[R5,R7]
340 ADD R6,R6,R8
350 ADD R7,R7,#4
360 CMP R7,#256
370 BLT tl
380 MOV R0,#1
390 MOV R1,R5
400 ADD R2,R5,#256
410 SWI xco%
420 MOVVC R0,#0
430 STR R0,[R4,#8]
440 MOV R0,#0
450 SWI xex%
460 ]
470 NEXT
480 IF skip% THEN PROCw("assembled; skipped the run"):CLOSE#Q%:END
490 ok%=1
500 SYS "MWC_Info" TO ver%,,,,,,,,lvl%
510 pb%!0=0:pb%!4=pg%:pb%!8=0
520 SYS "OS_Memory",&2200,pb%,1
530 pa%=pb%!8
540 SYS "OS_Memory",13,pa% AND NOT 4095,4096 TO ,,,U%
550 U%+=pa% AND 4095
560 PROCw("MWC version "+STR$ver%+", level "+STR$lvl%+"; page &"+STR$~pg%+" is physical &"+STR$~pa%+", uncached at &"+STR$~U%)
570 REM core 0
580 FOR i%=0 TO 252 STEP 4:pg%!i%=&5A000000+i%:NEXT
590 SYS "MWC_CacheOp",1,pg%,pg%+256
610 PROCcopy
620 bad%=FNcmp(&5A000000,4)
630 PROCw("core 0: wrote, cleaned, read uncached: "+STR$(64-bad%)+" of 64 words match")
640 IF bad% THEN ok%=0
650 REM a worker thread
660 blk%!0=pg%:blk%!4=&3C000000:blk%!8=-1:blk%!12=&01010101
670 st%=(stk%+4096) AND NOT 7
680 SYS "MWC_ThreadCreate",th,blk%,st%,0,0 TO h%
690 REPEAT:SYS "MWC_ThreadInfo",h% TO s%:UNTIL s%>=3
700 SYS "MWC_ThreadFree",h%
710 PROCcopy
720 bad%=FNcmp(&3C000000,&01010101)
730 PROCw("worker: wrote, cleaned (result "+STR$(blk%!8)+"), read uncached on core 0: "+STR$(64-bad%)+" of 64 words match")
740 IF bad% OR blk%!8<>0 THEN ok%=0
750 IF ok% THEN PROCres("pass: MWC_CacheOp clean reaches RAM, on core 0 and a worker") ELSE PROCres("FAIL: see above")
760 END
770 DEF PROCcopy:LOCAL i%:FOR i%=0 TO 252 STEP 4:chk%!i%=0:NEXT:A%=chk%:B%=U%:C%=256:CALL rdu:ENDPROC
780 DEF FNcmp(v%,s%):LOCAL i%,n%:FOR i%=0 TO 252 STEP 4:IF chk%!i%<>v%+(i% DIV 4)*s% THEN n%+=1
800 NEXT:=n%
810 DEF PROCw(s$):IF Q%<>0 THEN BPUT#Q%,s$
815 ENDPROC
820 DEF PROCres(s$):PROCw(s$):IF Q%<>0 THEN CLOSE#Q%:Q%=0
825 SYS "OS_SetVarVal","MWC$Test22aRes",s$,LEN s$,0,4:ENDPROC
830 DEF FNenv:LOCAL a$:SYS "OS_GetEnv" TO a$:=a$
