REM !Cores: what the cores of a multicore RISC OS machine are doing, with
REM MWC: each worker core's load and the thread on it, and the tasks with
REM threads on the workers. Needs MWC 0.03 (interface level 2).
REM Multicore project, 2026-12-01.
ON ERROR PROCerror : END
DIM b% 1024, st% 2048, ttl% 16, ib% 64, mb% 64
DIM th%(127), tid%(127), twi%(127), tst%(127), tco%(127), tt(127)
DIM ph%(127), pt(127)
DIM kid%(63), kwi%(63), klive%(63), kon%(63), kcpu(63), ktot(63)
DIM prevb(8), pct(8), cur%(8), cfl%(8)
SYS "Wimp_Initialise",310,&4B534154,"Cores",0 TO ,task%
mwc%=FALSE : nw%=0 : nt%=0 : nk%=0 : pn%=0 : prevnow=0 : msg$="" : fwdr=0 : waitr=0 : live%=0 : made%=0 : prevfwd=0 : prevwait=0
PROCiconbar
PROCwindow
PROCmenu
open%=FALSE : quit%=FALSE
SYS "OS_ReadMonotonicTime" TO next%
REPEAT
  SYS "Wimp_PollIdle",0,b%,next% TO r%
  CASE r% OF
  WHEN 0
    SYS "OS_ReadMonotonicTime" TO now%
    IF now%-next%>=0 THEN
      next%=now%+100
      IF open% THEN PROCsample : SYS "Wimp_ForceRedraw",win%,0,-2000,1400,0
    ENDIF
  WHEN 1 : PROCredraw
  WHEN 2 : SYS "Wimp_OpenWindow",,b%
  WHEN 3 : SYS "Wimp_CloseWindow",,b% : open%=FALSE
  WHEN 6 : PROCclick
  WHEN 9 : PROCmenusel
  WHEN 17 : PROCmsg
  WHEN 18 : PROCmsg
  ENDCASE
UNTIL quit%
SYS "Wimp_CloseDown",task%,&4B534154
END

DEF PROCiconbar
b%!0=-1 : b%!4=0 : b%!8=0 : b%!12=68 : b%!16=68 : b%!20=&3002
$(b%+24)="!cores"
SYS "Wimp_CreateIcon",,b% TO ibar%
ENDPROC

DEF PROCwindow
$ttl%="Cores"
b%!0=200 : b%!4=300 : b%!8=1520 : b%!12=1040 : b%!16=0 : b%!20=0 : b%!24=-1
b%!28=&FF000002
b%?32=7 : b%?33=2 : b%?34=7 : b%?35=1 : b%?36=3 : b%?37=1 : b%?38=12 : b%?39=0
b%!40=0 : b%!44=-2000 : b%!48=1400 : b%!52=0
b%!56=&119 : b%!60=0 : b%!64=1 : b%!68=0
b%!72=ttl% : b%!76=-1 : b%!80=16 : b%!84=0
SYS "Wimp_CreateWindow",,b% TO win%
ENDPROC

DEF PROCmenu
$mb%="Cores" : mb%?12=7 : mb%?13=2 : mb%?14=7 : mb%?15=0
mb%!16=160 : mb%!20=44 : mb%!24=0
mb%!28=&80 : mb%!32=-1 : mb%!36=&07000021 : $(mb%+40)="Quit"
ENDPROC

DEF PROCclick
IF b%!12=-2 THEN
  IF b%!8=2 THEN SYS "Wimp_CreateMenu",,mb%,b%!0-64,96+44 ELSE PROCopen
ENDIF
ENDPROC

DEF PROCopen
b%!0=win% : SYS "Wimp_GetWindowState",,b%
b%!28=-1 : SYS "Wimp_OpenWindow",,b%
open%=TRUE : PROCsample
ENDPROC

DEF PROCmsg
IF b%!16=0 THEN quit%=TRUE
ENDPROC

DEF PROCmenusel
IF b%!0=0 THEN quit%=TRUE
ENDPROC

DEF FNf2(x) : LOCAL c% : c%=INT(x*100+0.5)
=STR$(c% DIV 100)+"."+RIGHT$("0"+STR$(c% MOD 100),2)

DEF FNu(x%) : IF x%<0 THEN =x%+2^32
=x%
DEF FNu64(p%) =FNu(p%!0)+(p%!4)*2^32

REM Read MWC's statistics and its threads; work out loads since last time
DEF PROCsample
LOCAL n%,f%,now,dt,c%,o%,busy,h%,id%,wi%,s%,co%,lo%,hi%,mv%,sl%,i%,j%,d,k%,fr
SYS "XMWC_ReadStats",st%,2048 TO n% ;f%
IF (f% AND 1)<>0 OR n%>2048 THEN mwc%=FALSE : msg$="MWC 0.03 or later isn't loaded" : ENDPROC
IF st%!0<2 THEN mwc%=FALSE : msg$="This MWC is too old (interface level 2 needed)" : ENDPROC
mwc%=TRUE : nw%=st%!4 : fr=st%!8 : now=FNu64(st%+12)
dt=now-prevnow : IF prevnow=0 OR dt<=0 THEN dt=0
IF nw%>8 THEN nw%=8
IF nw%>0 THEN
FOR c%=1 TO nw%
  o%=st%+80+(c%-1)*32
  cfl%(c%)=o%!0 : cur%(c%)=o%!4 : busy=FNu64(o%+8)
  IF dt>0 THEN pct(c%)=(busy-prevb(c%))*100/dt ELSE pct(c%)=0
  IF pct(c%)>100 THEN pct(c%)=100
  IF pct(c%)<0 THEN pct(c%)=0
  prevb(c%)=busy
NEXT
ENDIF
live%=st%!20 : made%=st%!24
IF dt>0 THEN fwdr=(st%!52-prevfwd)*fr/dt : waitr=(st%!40-prevwait)*fr/dt
prevfwd=st%!52 : prevwait=st%!40
REM every thread
nt%=0 : h%=0
REPEAT
  SYS "XMWC_EnumThreads",h% TO h%,id%,wi%,s%,co%,lo%,hi%,mv%,sl% ;f%
  IF f% AND 1 THEN h%=0
  IF h%<>0 AND nt%<128 THEN th%(nt%)=h% : tid%(nt%)=id% : twi%(nt%)=wi% : tst%(nt%)=s% : tco%(nt%)=co% : tt(nt%)=FNu(lo%)+hi%*2^32 : nt%+=1
UNTIL h%=0
REM by task
nk%=0
IF nt%>0 THEN
FOR i%=0 TO nt%-1
  d=0 : IF pn%>0 THEN FOR j%=0 TO pn%-1 : IF ph%(j%)=th%(i%) THEN d=tt(i%)-pt(j%)
  IF pn%>0 THEN NEXT
  k%=-1 : IF nk%>0 THEN FOR j%=0 TO nk%-1 : IF kid%(j%)=tid%(i%) THEN k%=j%
  IF nk%>0 THEN NEXT
  IF k%<0 AND nk%<64 THEN k%=nk% : nk%+=1 : kid%(k%)=tid%(i%) : kwi%(k%)=twi%(i%) : klive%(k%)=0 : kon%(k%)=0 : kcpu(k%)=0 : ktot(k%)=0
  IF k%>=0 THEN
    IF tst%(i%)<3 OR tst%(i%)>=6 THEN klive%(k%)+=1
    IF tst%(i%)=1 THEN kon%(k%)+=1
    IF dt>0 THEN kcpu(k%)+=d*100/dt
    ktot(k%)+=tt(i%)/fr
  ENDIF
NEXT
FOR i%=0 TO nt%-1 : ph%(i%)=th%(i%) : pt(i%)=tt(i%) : NEXT
ENDIF
pn%=nt%
prevnow=now
ENDPROC

DEF FNname(wi%,id%)
LOCAL p%,f%,n$
IF wi%=0 THEN ="task &"+STR$~id%
SYS "XTaskManager_TaskNameFromHandle",wi% TO p% ;f%
IF f% AND 1 THEN ="task &"+STR$~wi%
n$="" : WHILE ?p%>=32 AND LEN n$<40 : n$+=CHR$?p% : p%+=1 : ENDWHILE
=n$

DEF FNtaskof(h%)
LOCAL i%
IF nt%=0 THEN ="thread &"+STR$~h%
FOR i%=0 TO nt%-1 : IF th%(i%)=h% THEN =FNname(twi%(i%),tid%(i%))
NEXT
="thread &"+STR$~h%

DEF PROCredraw
LOCAL more%,ox%,oy%
SYS "Wimp_RedrawWindow",,b% TO more%
ox%=b%!4-b%!20 : oy%=b%!16-b%!24
WHILE more%
  PROCdraw(ox%,oy%)
  SYS "Wimp_GetRectangle",,b% TO more%
ENDWHILE
ENDPROC

DEF PROCtext(x%,y%,t$)
SYS "Wimp_SetColour",7
VDU 5 : MOVE x%,y% : PRINT t$; : VDU 4
ENDPROC

DEF PROCdraw(ox%,oy%)
LOCAL y%,c%,k%,w%,t$
y%=oy%-24
IF NOT mwc% THEN PROCtext(ox%+16,y%,msg$) : ENDPROC
PROCtext(ox%+16,y%,"MWC: "+STR$nw%+" worker cores, "+STR$live%+" threads live, "+STR$made%+" made since MWC started")
y%-=56
PROCtext(ox%+16,y%,"Core 0   RISC OS and the desktop (its load isn't measured)")
IF nw%>0 THEN
FOR c%=1 TO nw%
  y%-=48
  PROCtext(ox%+16,y%,"Core "+STR$c%)
  SYS "Wimp_SetColour",3 : RECTANGLE FILL ox%+160,y%-30,500,28
  w%=500*pct(c%)/100
  IF w%>0 THEN SYS "Wimp_SetColour",10 : RECTANGLE FILL ox%+160,y%-30,w%,28
  PROCtext(ox%+680,y%,RIGHT$("  "+STR$INT(pct(c%)+0.5),3)+"%")
  IF cfl%(c%) AND 2 THEN t$="STOPPED (core fault)" ELSE IF cur%(c%)<>0 THEN t$="running "+FNtaskof(cur%(c%)) ELSE t$="idle"
  PROCtext(ox%+800,y%,t$)
NEXT
ENDIF
y%-=72
PROCtext(ox%+16,y%,"Tasks with threads on the worker cores (CPU: 100% is one core)")
y%-=44
PROCtext(ox%+16,y%,"Task") : PROCtext(ox%+560,y%,"Live") : PROCtext(ox%+680,y%,"On cores") : PROCtext(ox%+860,y%,"CPU now") : PROCtext(ox%+1040,y%,"CPU total")
IF nk%=0 THEN y%-=44 : PROCtext(ox%+16,y%,"(none)")
IF nk%>0 THEN
FOR k%=0 TO nk%-1
  y%-=44
  PROCtext(ox%+16,y%,LEFT$(FNname(kwi%(k%),kid%(k%)),32))
  PROCtext(ox%+560,y%,STR$klive%(k%)) : PROCtext(ox%+680,y%,STR$kon%(k%))
  PROCtext(ox%+860,y%,STR$INT(kcpu(k%)+0.5)+"%")
  PROCtext(ox%+1040,y%,FNf2(ktot(k%))+" s")
NEXT
ENDIF
y%-=72
PROCtext(ox%+16,y%,"SWIs sent to core 0: "+STR$INT(fwdr+0.5)+"/s    futex sleeps: "+STR$INT(waitr+0.5)+"/s")
ENDPROC

DEF PROCerror
LOCAL e%
e%=b%+512 : !e%=ERR : $(e%+4)=REPORT$+" (line "+STR$ERL+")"
SYS "Wimp_ReportError",e%,2,"Cores"
SYS "Wimp_CloseDown"
END
ENDPROC
