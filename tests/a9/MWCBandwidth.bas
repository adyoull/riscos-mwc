REM >bw  memory bandwidth on core 0 in user mode: read, write, copy (LDM/STM, 64 bytes a step)
REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
REM over 16 MB buffers (past the 1 MB L2), and a 256 KB one (L2 resident). MB/s, best of 3.
ON ERROR PROCout("error "+REPORT$+" at "+STR$ERL):END
size%=16*1024*1024
DIM a% size%+64, b% size%+64, code% 1024
a%=(a%+31) AND NOT 31: b%=(b%+31) AND NOT 31
FOR pass%=0 TO 2 STEP 2
P%=code%
[OPT pass%
.rd  STMFD R13!,{R4-R11,R14}
.rdl LDMIA R0!,{R2-R9}
     LDMIA R0!,{R2-R9}
     SUBS R1,R1,#64
     BGT rdl
     LDMFD R13!,{R4-R11,PC}
.wr  STMFD R13!,{R4-R11,R14}
     MOV R2,#0:MOV R3,#0:MOV R4,#0:MOV R5,#0:MOV R6,#0:MOV R7,#0:MOV R8,#0:MOV R9,#0
.wrl STMIA R0!,{R2-R9}
     STMIA R0!,{R2-R9}
     SUBS R1,R1,#64
     BGT wrl
     LDMFD R13!,{R4-R11,PC}
.cp  STMFD R13!,{R4-R11,R14}
.cpl LDMIA R1!,{R3-R10}
     STMIA R0!,{R3-R10}
     LDMIA R1!,{R3-R10}
     STMIA R0!,{R3-R10}
     SUBS R2,R2,#64
     BGT cpl
     LDMFD R13!,{R4-R11,PC}
]
NEXT
r$="bw: "
r$+=FNrun(size%,64)+" | "+FNrun(256*1024,2048)
PROCout(r$)
END
DEF FNrun(n%,reps%)
LOCAL best,t,i%,k%,s$,mb
mb=n%*reps%/1048576
FOR k%=0 TO 2
best=1E9
FOR j%=1 TO 3
SYS "OS_ReadMonotonicTime" TO t0%
FOR i%=1 TO reps%
CASE k% OF
WHEN 0: A%=a%:B%=n%:CALL rd
WHEN 1: A%=b%:B%=n%:CALL wr
WHEN 2: A%=b%:B%=a%:C%=n%:CALL cp
ENDCASE
NEXT
SYS "OS_ReadMonotonicTime" TO t1%
t=(t1%-t0%)/100: IF t<best THEN best=t
NEXT
IF best<=0 THEN best=0.01
s$+=MID$("rdwrcp",k%*2+1,2)+" "+STR$(INT(mb/best))+" "
NEXT
=STR$(n%DIV1024)+"K: "+s$
DEF PROCout(x$)
LOCAL f%
SYS "OS_SetVarVal","MWC$BWRes",x$,LEN x$,0,0
f%=OPENOUT("<MWCbw$Dir>.bwres"):BPUT#f%,x$:CLOSE#f%
ENDPROC
