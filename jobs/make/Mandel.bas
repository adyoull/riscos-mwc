REM MWC Mandelbrot: the same picture on one worker core, then on all of them.
REM Click in the window to do it again; close it to quit.
REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
DIM m% 256
ON ERROR PROCfail:END
LIBRARY "<MWCJobs$Dir>.MWCJobs"
W%=640:H%=480:max%=2000
DIM w% 256,title% 128,prm% 64,pal% 1024,code% 512
DIM spr% W%*H%*4+128
PROCmwcj_init
PROCassemble
PROCsetup
m%!200=0
SYS "Wimp_Initialise",310,&4B534154,"MWC Mandelbrot",m%+200 TO ,task%
PROCwindow
quit%=FALSE:stage%=0:one%=0:drawn%=0
$title%="MWC Mandelbrot"
PROCbegin(1)
REPEAT
  SYS "OS_ReadMonotonicTime" TO now%
  IF stage%>0 THEN wait%=1 ELSE wait%=100
  SYS "Wimp_PollIdle",0,m%,now%+wait% TO e%
  CASE e% OF
    WHEN 0:IF stage%>0 THEN PROCwork
    WHEN 1:PROCredraw
    WHEN 2:SYS "Wimp_OpenWindow",,m%
    WHEN 3:quit%=TRUE
    WHEN 6:IF stage%=0 AND (m%!8 AND 5) THEN PROCbegin(1)
    WHEN 17,18:IF m%!16=0 THEN quit%=TRUE
  ENDCASE
UNTIL quit%
PROCmwcj_end
SYS "Wimp_CloseDown",task%,&4B534154
END

DEF PROCbegin(s%)
LOCAL A%
stage%=s%
A%=prm%:CALL clr%
PROCupdate
SYS "OS_ReadMonotonicTime" TO t0%
IF s%=1 THEN PROCmwcj_start(row%,prm%,H%,1) ELSE PROCmwcj_start(row%,prm%,H%,0)
ENDPROC

DEF PROCwork
LOCAL l%,t%,n%
l%=FNmwcj_poll(5)
SYS "OS_ReadMonotonicTime" TO t%
IF l%=0 OR t%-drawn%>20 THEN PROCupdate:drawn%=t%
IF l%>0 THEN ENDPROC
PROCmwcj_end
IF l%<0 THEN PROCtitle("the job crashed"):stage%=0:ENDPROC
n%=FNmwcj_cores
IF n%=0 THEN PROCtitle("no MWC: core 0 "+FNs(t%-t0%)):stage%=0:ENDPROC
IF stage%=1 THEN
  one%=t%-t0%
  PROCtitle("1 core "+FNs(one%)+", now "+STR$n%+"...")
  PROCbegin(2)
ELSE
  PROCtitle("1 core "+FNs(one%)+", "+STR$n%+" cores "+FNs(t%-t0%)+" (check "+STR$~FNsum+")")
  stage%=0
ENDIF
ENDPROC

DEF FNs(c%)=STR$(c%DIV100)+"."+RIGHT$("0"+STR$(c%MOD100),2)+" s"

DEF FNsum
LOCAL A%
A%=prm%
=USR(sum%)

DEF PROCtitle(a$)
$title%=LEFT$(a$,120)
SYS "Wimp_GetWindowOutline",,FNo
SYS "Wimp_ForceRedraw",-1,o%!4,o%!16-44,o%!12,o%!16
ENDPROC

DEF FNo
o%=m%+64:!o%=win%
=o%

DEF PROCupdate
SYS "Wimp_ForceRedraw",win%,0,-H%*2,W%*2,0
ENDPROC

DEF PROCredraw
LOCAL more%,x%,y%
SYS "Wimp_RedrawWindow",,m% TO more%
x%=m%!4-m%!20:y%=m%!16-m%!24
WHILE more%
  SYS "OS_SpriteOp",512+52,spr%,spr%+16,x%,y%-H%*2,0,0,0
  SYS "Wimp_GetRectangle",,m% TO more%
ENDWHILE
ENDPROC

DEF PROCsetup
LOCAL I%
!spr%=W%*H%*4+128:spr%!4=0:spr%!8=16:spr%!12=16
SYS "OS_SpriteOp",256+15,spr%,"mandel",0,W%,H%,&301680B5
pix%=spr%+16+spr%!(16+32)
FOR I%=0 TO 255
  pal%!(I%*4)=(128+127*SIN(I%*.09)) OR (128+127*SIN(I%*.07+2))<<8 OR (128+127*SIN(I%*.05+4))<<16
NEXT
REM 4.28 fixed point: -2.25 to 0.75 across, 1.125 to -1.125 down
prm%!0=W%:prm%!4=W%*4:prm%!8=pix%
prm%!12=&DC000000:prm%!16=&12000000:prm%!20=&30000000 DIV W%
prm%!24=max%:prm%!28=pal%:prm%!32=W%*H%
ENDPROC

DEF PROCwindow
LOCAL I%
FOR I%=0 TO 88 STEP 4:w%!I%=0:NEXT
w%!0=200:w%!4=300:w%!8=200+W%*2:w%!12=300+H%*2:w%!16=0:w%!20=0:w%!24=-1
w%!28=&8F000002:w%?32=7:w%?33=2:w%?34=7:w%?35=1:w%?36=3:w%?37=1:w%?38=12:w%?39=0
w%!40=0:w%!44=-H%*2:w%!48=W%*2:w%!52=0
w%!56=&07000119:w%!60=3<<12:w%!64=1:w%!68=0
w%!72=title%:w%!76=-1:w%!80=127:w%!84=0
$title%="MWC Mandelbrot"
SYS "Wimp_CreateWindow",,w% TO win%
!m%=win%:SYS "Wimp_GetWindowState",,m%:m%!28=-1:SYS "Wimp_OpenWindow",,m%
ENDPROC

DEF PROCassemble
LOCAL P%,O%
FOR O%=0 TO 2 STEP 2
P%=code%
[OPT O%
.row% STMFD R13!,{R4-R11,R14}
LDMIA R0,{R2-R9}
MLA R4,R1,R3,R4
MUL R10,R1,R7
SUB R6,R6,R10
.px% MOV R0,#0
MOV R1,#0
MOV R10,#0
.it% SMULL R3,R11,R0,R0
SMULL R14,R12,R1,R1
ADD R11,R11,R12
CMP R11,#&4000000
BHS out%
SUB R11,R11,R12
MOV R3,R3,LSR #28
ORR R3,R3,R11,LSL #4
MOV R14,R14,LSR #28
ORR R14,R14,R12,LSL #4
SMULL R11,R12,R0,R1
MOV R11,R11,LSR #27
ORR R11,R11,R12,LSL #5
ADD R1,R11,R6
SUB R0,R3,R14
ADD R0,R0,R5
ADD R10,R10,#1
CMP R10,R8
BLT it%
.out% CMP R10,R8
MOVGE R3,#0
ANDLT R10,R10,#255
LDRLT R3,[R9,R10,LSL #2]
STR R3,[R4],#4
ADD R5,R5,R7
SUBS R2,R2,#1
BNE px%
LDMFD R13!,{R4-R11,PC}
.clr% LDR R1,[R0,#8]
LDR R2,[R0,#32]
MOV R3,#&808080 AND &FF0000
ORR R3,R3,#&8000
ORR R3,R3,#&80
.c1% STR R3,[R1],#4
SUBS R2,R2,#1
BNE c1%
MOV PC,R14
.sum% LDR R1,[R0,#8]
LDR R2,[R0,#32]
MOV R0,#0
.s1% LDR R3,[R1],#4
EOR R0,R3,R0,ROR #27
SUBS R2,R2,#1
BNE s1%
MOV PC,R14
]
NEXT
SYS "OS_SynchroniseCodeAreas",1,code%,P%-4
ENDPROC

DEF PROCfail
LOCAL a$
a$=REPORT$+" at line "+STR$ERL
ON ERROR OFF
!m%=255:$(m%+4)=a$+CHR$0
SYS "XWimp_ReportError",m%,1,"MWC Mandelbrot"
ENDPROC
