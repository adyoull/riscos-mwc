REM !Cores 0.6.4: a system monitor for multicore RISC OS with MWC. It looks
REM like RISC OS (grey window, bevelled groups, white wells, Homerton) and
REM works like the Linux System Monitor and RISC3D's stats panel.
REM  Resources: a 60 s CPU history (core 0 and each worker), a card per
REM    core (load, what's running, which tasks used it in the last second).
REM  Tasks: every Wimp task's time on core 0 and on the workers.
REM  Threads: each task's threads on the workers, as a tree under the
REM    core-0 thread that made them.
REM  Memory: where the RAM is (applications, RMA, dynamic areas, free), and
REM    every dynamic area.
REM Core 0's time per task needs MWC 0.05 (interface level 4); parents and
REM names level 3; MWC 0.03 shows the workers only.
REM 0.6 (MWC 1.17, 21 Dec 2026): the Tasks, Threads and Memory tabs keep
REM    their heading still and scroll their list in a pane; the Threads tab
REM    shows each thread's priority (MWC level 16) and its Menu sets it;
REM    clicking a task in the Tasks tab opens its details.
REM 0.6.1 (22 Dec 2026, a review's fixes): a list that got shorter while
REM    scrolled, or a change of tab then, ended the program; rows of the last
REM    tab could be clicked; the priority menu checks it's still the same
REM    thread; windows size freely; only the rows in view are drawn.
REM 0.6.2 (22 Dec 2026): About on the icon bar menu.
REM 0.6.3 (23 Dec 2026): up to 16 cores (RISC OS on Linux uses all that Linux
REM    has); with more than four they get small cards on the Resources tab. If
REM    the cards don't all fit they scroll, between the history above and MWC
REM    and Memory, which stay at the bottom.
REM 0.6.4 (29 Dec 2026): MWC's modules are in !Boot.Resources.!Cores, so this
REM    can be anywhere else. When MWC isn't loaded, it says what's missing.
REM Multicore project, 2026-12-01.
ON ERROR PROCerror : END
NC%=15 : REM the most worker cores shown
MAXT%=256 : HN%=60 : W%=1200 : RH%=34 : DW%=1000 : sbw%=40
DIM b% 1024, gw% 64, st% 2048, ttl% 64, mb% 128, rt% 512, ab% 512
DIM th%(MAXT%), tid%(MAXT%), twi%(MAXT%), tst%(MAXT%), tco%(MAXT%), tpar%(MAXT%), ttag%(MAXT%), tmv%(MAXT%), tborn%(MAXT%)
DIM tt(MAXT%), tct(MAXT%,NC%), tcpu(MAXT%), tn$(MAXT%), tdone%(MAXT%)
DIM ph%(MAXT%), pborn%(MAXT%), pt(MAXT%), pct(MAXT%,NC%)
DIM kid%(32), kwi%(32), klive%(32), kon%(32), kcpu(32), ktot(32), kn$(32), ksh(32,NC%)
DIM prevb(NC%), pct1(NC%), cur%(NC%), cfl%(NC%), hist(NC%,HN%), cr%(NC%), cg%(NC%), cb%(NC%)
DIM tagl%(16)
REM (0.6) the list pane's rows: where each is and what it is; thread priorities
DIM rowy%(400), rowh%(400), tpri%(MAXT%), pm% 400, pmt% 200, pb% 64, dtl% 80, dblk% 64, ttop%(MAXT%)
DIM dln$(200), dlo$(200), dm%(12)
$(pmt%)="High (+8)" : $(pmt%+40)="Above normal (+4)" : $(pmt%+80)="Normal (0)" : $(pmt%+120)="Below normal (-4)" : $(pmt%+160)="Low (-8)"
REM core 0, per Wimp task (MWC_ReadCore0): handle, time, polls, and last time's
DIM c0b% 1200, c0h%(64), c0t(64), c0p%(64), c0n$(64), c0cpu(64), c0pr(64)
DIM q0h%(64), q0t(64), q0p%(64)
REM the Tasks tab: merged list, sorted
DIM xh%(96), xn$(96), xc0(96), xw(96), xth%(96), xt0(96), xtw(96), xpr(96), xo%(96), xm(96), xk(96)
REM memory: the Wimp's tasks and their slots; dynamic areas
DIM eb% 1024, mh%(80), mn$(80), ms(80), dn$(200), ds(200), dm(200), dno%(200), dso%(200), memh(HN%), blk% 32
cr%(0)=85 : cg%(0)=85 : cb%(0)=85
cr%(1)=221 : cg%(1)=0 : cb%(1)=0
cr%(2)=0 : cg%(2)=68 : cb%(2)=153
cr%(3)=0 : cg%(3)=153 : cb%(3)=0
cr%(4)=238 : cg%(4)=119 : cb%(4)=0
RESTORE +0
DATA 136,34,170, 0,153,170, 136,85,0, 238,85,170, 119,136,0, 68,153,238
DATA 136,0,34, 102,204,51, 85,85,204, 221,170,0, 34,68,85
FOR c%=5 TO NC% : READ cr%(c%),cg%(c%),cb%(c%) : NEXT
SYS "Wimp_Initialise",310,&4B534154,"Cores",0 TO ,task%
SYS "Font_FindFont",,"Homerton.Bold",10*16,10*16,0,0 TO fb%
SYS "Font_FindFont",,"Homerton.Medium",10*16,10*16,0,0 TO fm%
SYS "Font_FindFont",,"Corpus.Medium",9*16,9*16,0,0 TO fc%
SYS "Font_FindFont",,"Homerton.Bold",18*16,18*16,0,0 TO fbig%
idle0=0 : mwc%=FALSE : lvl%=0 : nw%=0 : nwall%=0 : nt%=0 : nk%=0 : pn%=0 : prevnow=0 : msg$="" : hint%=0 : fwdr=0 : waitr=0 : waker=0 : live%=0 : made%=0 : prevfwd=0 : prevwait=0 : prevwake=0 : hp%=0 : hn%=0 : ver%=0 : fr=1
pvh%=0 : poy%=0 : pane%=0 : popen%=FALSE : pext%=0 : curh%=0 : menuth%=0 : curmenu%=0 : dwin%=0 : dopen%=FALSE : dh%=0 : dname$="" : dext%=2000 : dconH%=900 : cw%=576
menub%=0 : throws%=0 : vis%=TRUE : vlo%=0 : vhi%=0 : ndo%=-1 : nxo%=-1
tab%=0 : rows%=0 : visH%=1600 : sized%=FALSE : nm%=0 : nd%=0 : mp%=0 : mn%=0 : conH%=1600 : ext%=0 : rx%=0 : totalmem=0 : freemem=0 : appmem=0 : rmamem=0 : damem=0 : sysmem=0 : nc0%=0 : nq0%=0 : c0cur%=0 : idlep=0 : c0ok%=FALSE : nx%=0
PROCbufinit
PROCmeminit
PROCiconbar
PROCwindow
PROCpanewin
PROCdetwin
PROCaboutwin
PROCmenu
open%=FALSE : quit%=FALSE
SYS "OS_ReadMonotonicTime" TO next%
REPEAT
  SYS "Wimp_PollIdle",0,b%,next% TO r%
  CASE r% OF
  WHEN 0 : PROCnull
  WHEN 1 : PROCredraw
  WHEN 2 : PROCopenreq
  WHEN 3 : PROCclosereq
  WHEN 6 : PROCclick
  WHEN 9 : PROCmenusel
  WHEN 17 : PROCmsg
  WHEN 18 : PROCmsg
  ENDCASE
UNTIL quit%
SYS "Font_LoseFont",fb% : SYS "Font_LoseFont",fm% : SYS "Font_LoseFont",fc% : SYS "Font_LoseFont",fbig%
SYS "Wimp_CloseDown",task%,&4B534154
END

DEF PROCnull
SYS "OS_ReadMonotonicTime" TO now%
IF now%-next%<0 THEN ENDPROC
next%=now%+100
IF open% OR dopen% THEN PROCmem : PROCsample : PROCupdate
IF open% THEN PROCextent : IF tab%=0 AND popen%<>FNrespane THEN PROCpanepos(FALSE) : PROCupdate
ENDPROC

DEF PROCmsg
IF b%!16=0 THEN quit%=TRUE
IF b%!16=&400C1 THEN PROCbufmake
ENDPROC

DEF PROCiconbar
b%!0=-1 : b%!4=0 : b%!8=0 : b%!12=68 : b%!16=68 : b%!20=&3002
$(b%+24)="!cores"
SYS "Wimp_CreateIcon",,b% TO ibar%
ENDPROC

DEF PROCwindow
$ttl%="Cores"
b%!0=160 : b%!4=1000 : b%!8=160+W% : b%!12=1000+1000 : b%!16=0 : b%!20=0 : b%!24=-1
b%!28=&BF008002
b%?32=7 : b%?33=2 : b%?34=7 : b%?35=1 : b%?36=3 : b%?37=1 : b%?38=12 : b%?39=0
b%!40=0 : b%!44=-3200 : b%!48=W% : b%!52=0
b%!56=&119 : b%!60=&3000 : b%!64=1 : b%!68=W%+(300<<16)
b%!72=ttl% : b%!76=-1 : b%!80=64 : b%!84=0
SYS "Wimp_CreateWindow",,b% TO win%
ENDPROC

DEF PROCmenu
$mb%="Cores" : mb%?12=7 : mb%?13=2 : mb%?14=7 : mb%?15=0
mb%!16=160 : mb%!20=44 : mb%!24=0
mb%!28=0 : mb%!32=awin% : mb%!36=&07000021 : $(mb%+40)="About"
mb%!52=&80 : mb%!56=-1 : mb%!60=&07000021 : $(mb%+64)="Quit"
ENDPROC

REM the About box: a menu dialogue, which the Wimp draws and closes itself
DEF PROCaboutwin
LOCAL i%,p%,q%,y%,a%,c$,l$,v$
SYS "OS_Byte",71,127 TO ,a%
c$=CHR$169 : IF a%=111 THEN c$=CHR$194+CHR$169 : REM the (C) sign, in UTF-8
$ab%="About Cores" : $(ab%+16)="R2" : $(ab%+20)="" : q%=ab%+24
b%!0=0 : b%!4=0 : b%!8=704 : b%!12=272 : b%!16=0 : b%!20=0 : b%!24=-1
b%!28=&84000012
b%?32=7 : b%?33=2 : b%?34=7 : b%?35=1 : b%?36=3 : b%?37=1 : b%?38=12 : b%?39=0
b%!40=0 : b%!44=-272 : b%!48=704 : b%!52=0
b%!56=&119 : b%!60=0 : b%!64=1 : b%!68=0
b%!72=ab% : b%!76=-1 : b%!80=16 : b%!84=10
RESTORE +0
DATA Name,"!Cores",Purpose,"Shows what each core is doing",Author,"Andrew Youll",Licence,"MIT",Version,"0.6.4 (29 Dec 2026)"
FOR i%=0 TO 4
  READ l$,v$ : IF i%=2 THEN v$=c$+" 2026 "+v$
  y%=-12-i%*52 : p%=b%+88+i%*64
  p%!0=8 : p%!4=y%-44 : p%!8=164 : p%!12=y% : p%!16=&17000311
  p%!20=q% : p%!24=ab%+20 : p%!28=LEN l$+1 : $q%=l$ : q%+=LEN l$+1
  p%!32=176 : p%!36=y%-44 : p%!40=692 : p%!44=y% : p%!48=&1700013D
  p%!52=q% : p%!56=ab%+16 : p%!60=LEN v$+1 : $q%=v$ : q%+=LEN v$+1
NEXT
SYS "Wimp_CreateWindow",,b% TO awin%
ENDPROC

DEF PROCclick
LOCAL x%,y%,ok%
IF b%!12=-2 THEN
  IF b%!8=2 THEN curmenu%=1 : SYS "Wimp_CreateMenu",,mb%,b%!0-64,96+88 ELSE PROCopen
  ENDPROC
ENDIF
IF b%!12=pane% AND pane%<>0 THEN PROCpaneclick : ENDPROC
IF b%!12<>win% THEN ENDPROC
x%=b%!0 : y%=b%!4
b%!0=win% : SYS "Wimp_GetWindowState",,b%
x%-=b%!4-b%!20 : y%-=b%!16-b%!24
IF y%>-56 AND y%<-12 THEN
  IF x%>=16 AND x%<156 THEN tab%=0
  IF x%>=162 AND x%<262 THEN tab%=1
  IF x%>=268 AND x%<388 THEN tab%=2
  IF x%>=394 AND x%<514 THEN tab%=3
  PROCmem
  SYS "Wimp_ForceRedraw",win%,0,-3200,W%,0
  ok%=FNrender(win%) : PROCextent : PROCpanepos(TRUE)
ENDIF
ENDPROC

DEF PROCopen
LOCAL ok%
b%!0=win% : SYS "Wimp_GetWindowState",,b%
b%!28=-1 : SYS "Wimp_OpenWindow",,b%
open%=TRUE : PROCmem : PROCsample : ok%=FNrender(win%)
IF NOT sized% AND tab%=0 THEN PROCfit : sized%=TRUE
PROCextent : PROCpanepos(FALSE)
ENDPROC

REM the first time it opens: as tall as the Resources tab (which then has no
REM spare space); after that the window keeps whatever size it's given
DEF PROCfit
LOCAL h%
h%=conH%
blk%!0=0 : blk%!4=-h% : blk%!8=W% : blk%!12=0
SYS "Wimp_SetExtent",win%,blk%
gw%!0=win% : SYS "Wimp_GetWindowState",,gw%
gw%!8=gw%!16-h% : IF gw%!8<140 THEN gw%!8=140
gw%!24=0 : SYS "Wimp_OpenWindow",,gw%
visH%=gw%!16-gw%!8 : ext%=h%
ENDPROC

DEF PROCmenusel
LOCAL p%,f%,n%,x%,y%
IF curmenu%=1 AND b%!0=1 THEN quit%=TRUE
IF curmenu%=1 AND b%!0=0 THEN
  SYS "Wimp_GetPointerInfo",,blk% : x%=blk%!0 : y%=blk%!4
  SYS "Wimp_CreateMenu",,awin%,x%-64,y%+136
ENDIF
IF curmenu%=2 AND b%!0>=0 AND b%!0<=4 AND menuth%<>0 THEN
  p%=VAL(MID$("+8+4 0-4-8",b%!0*2+1,2))
  REM still the thread the menu was opened on? (a handle can be used again)
  SYS "XMWC_ReadThread",menuth%,rt%,256 TO n% ;f%
  IF (f% AND 1)=0 THEN IF rt%!40=menub% AND (rt%!12<3 OR rt%!12>5) THEN SYS "XMWC_SetPriority",menuth%,p% TO ;f%
  PROCsample : PROCupdate
ENDIF
ENDPROC

REM a count's change; 0 if it went back (MWC was reloaded)
DEF FNpos(x%) : IF x%<0 THEN =0
=x%

DEF FNu(x%) : IF x%<0 THEN =x%+2^32
=x%
DEF FNu64(p%) =FNu(p%!0)+FNu(p%!4)*2^32
DEF FNz(p%)
LOCAL z$ : z$=""
WHILE ?p%<>0 AND LEN z$<15 : z$+=CHR$?p% : p%+=1 : ENDWHILE
=z$
DEF FNf1(x) : LOCAL c% : c%=INT(x*10+0.5)
=STR$(c% DIV 10)+"."+STR$(c% MOD 10)
DEF FNtime(s)
IF s<60 THEN =FNf1(s)+" s"
=STR$(INT(s/60))+":"+RIGHT$("0"+STR$(INT(s) MOD 60),2)

REM ---- sampling ----
DEF PROCsample
LOCAL n%,f%,now,dt,c%,o%,busy,h%,i%,j%,k%,d,s%,a1%,a2%,a3%,a4%,lo%,hi%,mv%
SYS "XOS_SWINumberFromString",,"MWC_ReadStats" TO ;f% : IF (f% AND 1)=0 THEN SYS "XMWC_ReadStats",st%,2048 TO n% ;f%
IF (f% AND 1)<>0 OR n%>2048 THEN mwc%=FALSE : msg$="MWC isn't loaded" : ENDPROC
IF st%!0<2 THEN mwc%=FALSE : msg$="This MWC is too old (interface level 2 needed)" : ENDPROC
SYS "XMWC_Info" TO ver% ;f%
mwc%=TRUE : lvl%=st%!0 : nw%=st%!4 : nwall%=nw% : fr=st%!8 : now=FNu64(st%+12)
IF nw%>NC% THEN nw%=NC%
dt=now-prevnow : IF prevnow=0 OR dt<=0 THEN dt=0
FOR c%=1 TO nw%
  o%=st%+80+(c%-1)*32
  cfl%(c%)=o%!0 : cur%(c%)=o%!4 : busy=FNu64(o%+8)
  IF dt>0 THEN pct1(c%)=(busy-prevb(c%))*100/dt ELSE pct1(c%)=0
  IF pct1(c%)>100 THEN pct1(c%)=100
  IF pct1(c%)<0 THEN pct1(c%)=0
  prevb(c%)=busy
NEXT
IF dt>0 THEN
  FOR c%=1 TO nw% : hist(c%,hp%)=pct1(c%) : NEXT
  hp%=(hp%+1) MOD HN% : IF hn%<HN% THEN hn%+=1
ENDIF
IF lvl%>=4 THEN PROCcore0(dt) ELSE c0ok%=FALSE
IF dt>0 THEN hist(0,(hp%-1+HN%) MOD HN%)=100-idlep
live%=st%!20 : made%=st%!24
IF dt>0 THEN fwdr=FNpos(st%!52-prevfwd)*fr/dt : waitr=FNpos(st%!40-prevwait)*fr/dt : waker=FNpos(st%!44-prevwake)*fr/dt
prevfwd=st%!52 : prevwait=st%!40 : prevwake=st%!44
REM every thread
nt%=0 : h%=0
REPEAT
  SYS "XMWC_EnumThreads",h% TO h%,a1%,a2%,a3%,a4%,lo%,hi%,mv% ;f%
  IF f% AND 1 THEN h%=0
  IF h%<>0 AND nt%<MAXT% THEN th%(nt%)=h% : tid%(nt%)=a1% : twi%(nt%)=a2% : tst%(nt%)=a3% : tco%(nt%)=a4% : tt(nt%)=FNu(lo%)+FNu(hi%)*2^32 : tmv%(nt%)=mv% : PROCreadth(nt%) : nt%+=1
UNTIL h%=0 OR nt%>=MAXT%
REM CPU now, from the last sample
nk%=0
IF nt%>0 THEN
FOR i%=0 TO nt%-1
  tcpu(i%)=0
  k%=-1
  IF pn%>0 THEN FOR j%=0 TO pn%-1 : IF ph%(j%)=th%(i%) AND pborn%(j%)=tborn%(i%) THEN k%=j%
  IF pn%>0 THEN NEXT
  IF k%>=0 AND dt>0 THEN tcpu(i%)=(tt(i%)-pt(k%))*100/dt
  tdone%(i%)=k%
NEXT
REM by task
FOR i%=0 TO nt%-1
  k%=-1
  IF nk%>0 THEN FOR j%=0 TO nk%-1 : IF kid%(j%)=tid%(i%) THEN k%=j%
  IF nk%>0 THEN NEXT
  IF k%<0 AND nk%<32 THEN k%=nk% : nk%+=1 : kid%(k%)=tid%(i%) : kwi%(k%)=twi%(i%) : klive%(k%)=0 : kon%(k%)=0 : kcpu(k%)=0 : ktot(k%)=0 : kn$(k%)=FNname(twi%(i%),tid%(i%)) : FOR c%=1 TO nw% : ksh(k%,c%)=0 : NEXT
  IF k%>=0 THEN
    IF tst%(i%)<3 OR tst%(i%)>=6 THEN klive%(k%)+=1
    IF tst%(i%)=1 THEN kon%(k%)+=1
    kcpu(k%)+=tcpu(i%) : ktot(k%)+=tt(i%)/fr
    j%=tdone%(i%)
    IF j%>=0 AND dt>0 THEN PROCshare(k%,i%,j%,dt)
  ENDIF
NEXT
REM keep this sample
FOR i%=0 TO nt%-1 : ph%(i%)=th%(i%) : pborn%(i%)=tborn%(i%) : pt(i%)=tt(i%) : FOR c%=1 TO nw% : pct(i%,c%)=tct(i%,c%) : NEXT : NEXT
ENDIF
pn%=nt% : prevnow=now
REM the tree's tops and its number of rows, once a sample
IF nt%>0 THEN FOR i%=0 TO nt%-1 : ttop%(i%)=FNtop(i%) : NEXT
throws%=FNthrows
PROCmerge
ENDPROC

REM add thread i%'s time on each core since the last sample (j%) to task k%'s.
REM On RISC OS on Linux all of a thread's time is given to the core it's on
REM now, so when it moves, a core's time goes down: count what's new there
DEF PROCshare(k%,i%,j%,dt)
LOCAL c%,mv%
FOR c%=1 TO nw% : IF tct(i%,c%)<pct(j%,c%) THEN mv%=TRUE
NEXT
IF mv% THEN
  IF tco%(i%)>=1 AND tco%(i%)<=nw% THEN ksh(k%,tco%(i%))+=tcpu(i%)
ELSE
  FOR c%=1 TO nw% : ksh(k%,c%)+=(tct(i%,c%)-pct(j%,c%))*100/dt : NEXT
ENDIF
ENDPROC

REM core 0's time per Wimp task, from the Wimp filters (MWC level 4)
DEF PROCcore0(dt)
LOCAL n%,f%,i%,j%,o%,now,st,idle
SYS "XMWC_ReadCore0",c0b%,1200 TO n% ;f%
IF (f% AND 1)<>0 OR n%>1200 THEN c0ok%=FALSE : ENDPROC
c0ok%=TRUE
now=FNu64(c0b%+8) : st=FNu64(c0b%+24) : c0cur%=c0b%!4
idle=FNu64(c0b%+16) : IF c0cur%=0 AND st>0 THEN idle+=now-st
nc0%=c0b%!0 : IF nc0%>64 THEN nc0%=64
IF nc0%>0 THEN
FOR i%=0 TO nc0%-1
  o%=c0b%+32+i%*16
  c0h%(i%)=o%!0 : c0t(i%)=FNu64(o%+4) : c0p%(i%)=o%!12
  IF c0h%(i%)=c0cur% AND st>0 THEN c0t(i%)+=now-st
  c0cpu(i%)=0 : c0pr(i%)=0
  IF nq0%>0 THEN FOR j%=0 TO nq0%-1 : IF q0h%(j%)=c0h%(i%) AND dt>0 THEN c0cpu(i%)=(c0t(i%)-q0t(j%))*100/dt : c0pr(i%)=(c0p%(i%)-q0p%(j%))*fr/dt
  IF nq0%>0 THEN NEXT
  IF c0cpu(i%)<0 THEN c0cpu(i%)=0
  c0n$(i%)=FNname(c0h%(i%),-1)
NEXT
FOR i%=0 TO nc0%-1 : q0h%(i%)=c0h%(i%) : q0t(i%)=c0t(i%) : q0p%(i%)=c0p%(i%) : NEXT
ENDIF
IF dt>0 AND idle0>0 THEN idlep=(idle-idle0)*100/dt ELSE idlep=100
IF idlep>100 THEN idlep=100
IF idlep<0 THEN idlep=0
idle0=idle : nq0%=nc0%
ENDPROC

REM the Tasks tab's list: every Wimp task core 0 has seen, with its worker
REM threads, then tasks with threads that aren't Wimp tasks; busiest first
DEF PROCmerge
LOCAL i%,k%,j%,t%,done%
nx%=0
REM every Wimp task (TaskManager's list), with its slot and its core-0 time
IF nm%>0 THEN
  FOR i%=0 TO nm%-1
    IF nx%<96 THEN xh%(nx%)=mh%(i%) : xn$(nx%)=mn$(i%) : xm(nx%)=ms(i%) : xc0(nx%)=-1 : xt0(nx%)=-1 : xpr(nx%)=-1 : xw(nx%)=0 : xtw(nx%)=0 : xth%(nx%)=0 : nx%+=1
  NEXT
ENDIF
IF c0ok% AND nc0%>0 AND nx%>0 THEN
  FOR i%=0 TO nc0%-1
    FOR j%=0 TO nx%-1
      IF (xh%(j%) AND &FFFF)=(c0h%(i%) AND &FFFF) THEN xc0(j%)=c0cpu(i%) : xt0(j%)=c0t(i%)/fr : xpr(j%)=c0pr(i%)
    NEXT
  NEXT
ENDIF
REM tasks with threads on the workers
IF nk%>0 THEN
  FOR k%=0 TO nk%-1
    j%=-1
    IF nx%>0 AND kwi%(k%)<>0 THEN FOR i%=0 TO nx%-1 : IF (xh%(i%) AND &FFFF)=(kwi%(k%) AND &FFFF) THEN j%=i%
    IF nx%>0 AND kwi%(k%)<>0 THEN NEXT
    IF j%<0 AND nx%<96 THEN j%=nx% : nx%+=1 : xh%(j%)=kwi%(k%) : xn$(j%)=kn$(k%) : xm(j%)=-1 : xc0(j%)=-1 : xt0(j%)=-1 : xpr(j%)=-1
    IF j%>=0 THEN xw(j%)=kcpu(k%) : xtw(j%)=ktot(k%) : xth%(j%)=klive%(k%)
  NEXT
ENDIF
REM busiest first, then the most memory
IF nx%>0 THEN
  IF nx%<>nxo% THEN FOR i%=0 TO nx%-1 : xo%(i%)=i% : NEXT
  nxo%=nx%
  FOR i%=0 TO nx%-1 : xk(i%)=INT(FNtot(i%)*10+0.5)*1E7+FNpos(xm(i%)/1024) : NEXT
  REPEAT
    done%=TRUE
    IF nx%>1 THEN FOR i%=0 TO nx%-2 : IF xk(xo%(i%))<xk(xo%(i%+1)) THEN t%=xo%(i%) : xo%(i%)=xo%(i%+1) : xo%(i%+1)=t% : done%=FALSE
    IF nx%>1 THEN NEXT
  UNTIL done%
ENDIF
ENDPROC

DEF FNtot(i%)
IF xc0(i%)<0 THEN =xw(i%)
=xc0(i%)+xw(i%)

REM ---- memory ----
DEF PROCmeminit
LOCAL pg%,ps%,f%
SYS "XOS_Memory",8+(1<<8) TO ,pg%,ps% ;f%
IF (f% AND 1)=0 THEN totalmem=FNu(pg%)*ps%
IF totalmem<=0 THEN SYS "XOS_ReadMemMapInfo" TO ps%,pg% ;f% : IF (f% AND 1)=0 THEN totalmem=FNu(pg%)*ps%
ENDPROC
REM RAM: TaskManager's tasks and slots, every dynamic area, the free pool
DEF PROCmem
LOCAL r0%,e%,p%,f%,a%,sz%,mx%,np%,i%,j%,t%,done%
SYS "XOS_ReadDynamicArea",6 TO ,freemem ;f%
IF f% AND 1 THEN freemem=0
freemem=FNu(freemem)
nm%=0 : appmem=0 : r0%=0
REPEAT
  SYS "XTaskManager_EnumerateTasks",r0%,eb%,1024 TO r0%,e% ;f%
  IF f% AND 1 THEN r0%=-1 : e%=eb%
  p%=eb%
  WHILE p%<e% AND nm%<80
    mh%(nm%)=!p% : mn$(nm%)=FNctl(p%!4) : ms(nm%)=FNu(p%!8) : appmem+=ms(nm%) : nm%+=1 : p%+=16
  ENDWHILE
UNTIL r0%<0
REM the areas: for the Resources and Memory tabs' bar and list, and a task's
REM details; not while only the Tasks or Threads tab shows
IF nd%>0 AND tab%>=1 AND tab%<=2 AND NOT dopen% THEN PROCmemsum : ENDPROC
nd%=0 : damem=0 : rmamem=0 : a%=-1
REPEAT
  SYS "XOS_DynamicArea",3,a% TO ,a% ;f%
  IF f% AND 1 THEN a%=-1
  IF a%<>-1 AND nd%<200 THEN
    SYS "XOS_DynamicArea",2,a% TO ,,sz%,,,mx%,,,np% ;f%
    IF (f% AND 1)=0 THEN dno%(nd%)=a% : ds(nd%)=FNu(sz%) : dm(nd%)=FNu(mx%) : dn$(nd%)=FNctl(np%) : nd%+=1
  ENDIF
UNTIL a%=-1
IF nd%>0 THEN
  IF nd%<>ndo% THEN FOR i%=0 TO nd%-1 : dso%(i%)=i% : NEXT
  ndo%=nd%
  FOR i%=0 TO nd%-1
    IF dno%(i%)=1 THEN rmamem=ds(i%)
    IF dno%(i%)<>6 AND dno%(i%)<>1 THEN damem+=ds(i%)
  NEXT
  REPEAT
    done%=TRUE
    IF nd%>1 THEN FOR i%=0 TO nd%-2 : IF ds(dso%(i%))<ds(dso%(i%+1)) THEN t%=dso%(i%) : dso%(i%)=dso%(i%+1) : dso%(i%+1)=t% : done%=FALSE
    IF nd%>1 THEN NEXT
  UNTIL done%
ENDIF
PROCmemsum
ENDPROC

DEF PROCmemsum
sysmem=totalmem-freemem-appmem-rmamem-damem : IF sysmem<0 THEN sysmem=0
IF totalmem>0 THEN memh(mp%)=(totalmem-freemem)*100/totalmem
mp%=(mp%+1) MOD HN% : IF mn%<HN% THEN mn%+=1
ENDPROC

DEF FNctl(p%)
LOCAL z$ : z$=""
IF p%=0 THEN =""
WHILE ?p%>=32 AND LEN z$<40 : z$+=CHR$?p% : p%+=1 : ENDWHILE
=z$

DEF FNmb(b)
IF b<0 THEN =""
IF b>=1024*1024*1024 THEN =FNf1(b/1024/1024/1024)+" GB"
IF b>=1024*1024 THEN =STR$INT(b/1024/1024+0.5)+" MB"
=STR$INT(b/1024+0.5)+" KB"

REM the window's height follows what the tab shows, so it scrolls only when
REM it has to
REM the window's size is the user's; the extent is what the tab shows, but
REM never less than the window (lists fill the window, so there's no spare
REM space, and only scroll when they're longer)
DEF PROCextent
LOCAL h%
gw%!0=win% : SYS "Wimp_GetWindowState",,gw%
visH%=gw%!16-gw%!8
h%=visH%
IF tab%=0 AND mwc% THEN h%=FNresH
IF h%=ext% THEN ENDPROC
REM the scroll first: an extent that leaves out what's in view is an error
IF gw%!24<visH%-h% THEN gw%!24=visH%-h% : IF gw%!32 AND (1<<16) THEN SYS "Wimp_OpenWindow",,gw%
ext%=h%
blk%!0=0 : blk%!4=-h% : blk%!8=W% : blk%!12=0
SYS "Wimp_SetExtent",win%,blk%
IF gw%!32 AND (1<<16) THEN SYS "Wimp_OpenWindow",,gw%
ENDPROC

REM one thread's details: MWC_ReadThread (level 3), or what EnumThreads gave
DEF PROCreadth(i%)
LOCAL n%,f%,c%
tpar%(i%)=0 : ttag%(i%)=0 : tn$(i%)="" : tborn%(i%)=0
FOR c%=1 TO NC% : tct(i%,c%)=0 : NEXT
IF lvl%>=3 THEN
  SYS "XMWC_ReadThread",th%(i%),rt%,512 TO n% ;f%
  IF (f% AND 1)=0 AND n%<=512 THEN
    tst%(i%)=rt%!12 : tco%(i%)=rt%!16 : tpar%(i%)=rt%!20 : ttag%(i%)=rt%!24
    tt(i%)=FNu64(rt%+32) : tborn%(i%)=rt%!40 : tmv%(i%)=rt%!48 : tn$(i%)=FNz(rt%+64)
    FOR c%=1 TO nw% : tct(i%,c%)=FNu64(rt%+80+(c%-1)*8) : NEXT
  ENDIF
ENDIF
tpri%(i%)=0
IF lvl%>=16 THEN SYS "XMWC_SetPriority",th%(i%),&80000000 TO n% ;f% : IF (f% AND 1)=0 THEN tpri%(i%)=n%
ENDPROC

DEF FNname(wi%,id%)
LOCAL p%,f%,n$
IF wi%=0 THEN ="(not a Wimp task) &"+STR$~id%
SYS "XTaskManager_TaskNameFromHandle",wi% TO p% ;f%
IF (f% AND 1) AND id%=-1 THEN ="(ended) &"+STR$~(wi% AND &FFFF)
IF f% AND 1 THEN ="task &"+STR$~wi%
n$="" : WHILE ?p%>=32 AND LEN n$<40 : n$+=CHR$?p% : p%+=1 : ENDWHILE
=n$

DEF FNthr(i%)
IF tn$(i%)<>"" THEN =tn$(i%)
="thread"

DEF FNtaskof(h%)
LOCAL i%,k%
IF nt%=0 THEN ="thread &"+STR$~h%
FOR i%=0 TO nt%-1
  IF th%(i%)=h% THEN
    FOR k%=0 TO nk%-1 : IF kid%(k%)=tid%(i%) THEN =FNthr(i%)+"   ("+kn$(k%)+", &"+STR$~h%+")"
    NEXT
  ENDIF
NEXT
="thread &"+STR$~h%

DEF FNstate(s%)
IF s%=0 THEN ="queued"
IF s%=1 THEN ="running"
IF s%=2 THEN ="waiting"
IF s%=3 THEN ="finished"
IF s%=4 THEN ="killed"
IF s%=5 THEN ="FAULTED"
="SWI on core 0"

REM ---- (0.6) the list pane, the details window ----
REM The Tasks, Threads and Memory tabs keep their heading (and the Memory
REM tab its bar) still: the window doesn't scroll for them, and their list
REM is a pane, a child window (the Wimp's nested windows) over the table.
REM (0.6.3) The Resources tab's cards are in it too, when they don't all fit.
DEF PROCpanewin
b%!0=0 : b%!4=0 : b%!8=400 : b%!12=400 : b%!16=0 : b%!20=0 : b%!24=-1
b%!28=&90000020
b%?32=7 : b%?33=2 : b%?34=7 : b%?35=0 : b%?36=3 : b%?37=1 : b%?38=12 : b%?39=0
b%!40=0 : b%!44=-3200 : b%!48=W% : b%!52=0
b%!56=0 : b%!60=&3000 : b%!64=1 : b%!68=0
b%!72=0 : b%!76=0 : b%!80=0 : b%!84=0
SYS "Wimp_CreateWindow",,b% TO pane%
ENDPROC

DEF PROCdetwin
$dtl%="Task"
b%!0=260 : b%!4=360 : b%!8=260+DW% : b%!12=360+900 : b%!16=0 : b%!20=0 : b%!24=-1
b%!28=&BF008002
b%?32=7 : b%?33=2 : b%?34=7 : b%?35=1 : b%?36=3 : b%?37=1 : b%?38=12 : b%?39=0
b%!40=0 : b%!44=-2000 : b%!48=DW% : b%!52=0
b%!56=&119 : b%!60=&3000 : b%!64=1 : b%!68=DW%+(300<<16)
b%!72=dtl% : b%!76=-1 : b%!80=80 : b%!84=0
SYS "Wimp_CreateWindow",,b% TO dwin%
ENDPROC

DEF PROCopenreq
LOCAL h%,v%
h%=b%!16-b%!8 : v%=visH%
IF b%!0=win% AND h%>ext% THEN ext%=h% : blk%!0=0 : blk%!4=-h% : blk%!8=W% : blk%!12=0 : SYS "Wimp_SetExtent",win%,blk%
IF b%!0=dwin% AND h%>dext% THEN dext%=h% : blk%!0=0 : blk%!4=-h% : blk%!8=DW% : blk%!12=0 : SYS "Wimp_SetExtent",dwin%,blk%
IF b%!0=win% THEN
  SYS "Wimp_OpenWindow",,b% : PROCextent : PROCpanepos(FALSE)
  REM MWC and Memory are at the bottom of the Resources tab: they've moved
  IF tab%=0 AND h%<>v% THEN SYS "Wimp_ForceRedraw",win%,0,-ext%,W%,0
  ENDPROC
ENDIF
IF b%!0=pane% THEN SYS "Wimp_OpenWindow",,b%,&4B534154,win%,0 : ENDPROC
SYS "Wimp_OpenWindow",,b%
ENDPROC

DEF PROCclosereq
IF b%!0=win% THEN
  IF popen% THEN pb%!0=pane% : SYS "Wimp_CloseWindow",,pb% : popen%=FALSE
  SYS "Wimp_CloseWindow",,b% : open%=FALSE : ENDPROC
ENDIF
IF b%!0=dwin% THEN SYS "Wimp_CloseWindow",,b% : dopen%=FALSE : ENDPROC
SYS "Wimp_CloseWindow",,b%
ENDPROC

REM where the pane goes: over the table, under its heading bar; force%: a
REM new tab (back to its top)
DEF PROCpanepos(force%)
LOCAL t%,bt%,l%,r%,top%,bot%,sy%,h%
IF pane%=0 THEN ENDPROC
IF NOT open% OR (tab%<3 AND NOT mwc%) THEN PROCpaneshut : ENDPROC
IF tab%=0 AND NOT FNrespane THEN PROCpaneshut : ENDPROC
gw%!0=win% : SYS "Wimp_GetWindowState",,gw%
IF tab%=3 THEN t%=240+36 : bt%=18 ELSE t%=76+36 : bt%=58
IF tab%=0 THEN t%=FNrestop-6 : bt%=304
l%=gw%!4+18 : r%=gw%!4+W%-18-sbw% : IF r%>gw%!12-18-sbw% THEN r%=gw%!12-18-sbw%
top%=gw%!16-gw%!24-t% : bot%=gw%!16-gw%!24-ext%+bt%
IF top%-bot%<40 OR r%-l%<100 THEN PROCpaneshut : ENDPROC
sy%=0
IF popen% AND NOT force% THEN pb%!0=pane% : SYS "Wimp_GetWindowState",,pb% : sy%=pb%!24
pvh%=top%-bot%
h%=FNpaneh
IF sy%<pvh%-h% THEN sy%=pvh%-h%
IF h%>pext% THEN PROCpanext(h%)
pb%!0=pane% : pb%!4=l% : pb%!8=bot% : pb%!12=r% : pb%!16=top% : pb%!20=0 : pb%!24=sy% : pb%!28=-1
SYS "Wimp_OpenWindow",,pb%,&4B534154,win%,0
popen%=TRUE
IF h%<pext% THEN PROCpanext(h%)
IF force% THEN rows%=0 : SYS "Wimp_ForceRedraw",pane%,0,-20000,W%,0
ENDPROC

DEF PROCpaneshut
IF popen% THEN pb%!0=pane% : SYS "Wimp_CloseWindow",,pb%
popen%=FALSE
ENDPROC

REM how tall the pane's list is, but never less than its visible height
DEF FNpaneh
LOCAL h%
h%=64
IF tab%=0 THEN h%=FNcardsh+22
IF tab%=3 THEN h%=nd%*RH%+16
IF tab%=1 THEN h%=nx%*RH%+16
IF tab%=2 THEN h%=throws%*RH%+nk%*8+16
IF h%<pvh% THEN h%=pvh%
=h%

DEF PROCpanext(h%)
pext%=h%
blk%!0=0 : blk%!4=-h% : blk%!8=W% : blk%!12=0
SYS "Wimp_SetExtent",pane%,blk%
ENDPROC

REM the pane's extent for the list as it is now, its scroll put right first
DEF PROCpaneext
LOCAL h%
h%=FNpaneh
IF h%=pext% THEN ENDPROC
pb%!0=pane% : SYS "Wimp_GetWindowState",,pb%
IF pb%!24<pvh%-h% THEN pb%!24=pvh%-h% : SYS "Wimp_OpenWindow",,pb%,&4B534154,win%,0
PROCpanext(h%)
ENDPROC

REM the details window's extent, from what it showed last
DEF PROCdetext
LOCAL h%,v%
dblk%!0=dwin% : SYS "Wimp_GetWindowState",,dblk%
v%=dblk%!16-dblk%!8 : h%=dconH% : IF h%<v% THEN h%=v%
IF h%=dext% THEN ENDPROC
IF dblk%!24<v%-h% THEN dblk%!24=v%-h% : SYS "Wimp_OpenWindow",,dblk%
dext%=h%
blk%!0=0 : blk%!4=-h% : blk%!8=DW% : blk%!12=0
SYS "Wimp_SetExtent",dwin%,blk%
ENDPROC

DEF PROCdrawpane(ox%,oy%)
bg%=&FFFFFF00
PROCbox(ox%,oy%-pext%-400,W%,pext%+400,255,255,255)
rows%=0 : poy%=oy% : rx%=ox%+W%-36-sbw%
IF tab%=0 THEN
  PROCbox(ox%,oy%-pext%-400,W%,pext%+400,221,221,221) : bg%=&DDDDDD00
  IF nw%>3 THEN PROCcards(ox%+8,oy%-22,268,12) ELSE PROCcards(ox%+8,oy%-22,548,12)
  ENDPROC
ENDIF
IF tab%=3 THEN PROCmemrows(ox%-18,oy%-22)
IF tab%=1 THEN PROCtaskrows(ox%-18,oy%-22)
IF tab%=2 THEN PROCthreadrows(ox%-18,oy%-22)
bg%=&DDDDDD00
ENDPROC

REM a click in the pane: Select on a task opens its details; Menu on a
REM thread sets its priority
DEF PROCpaneclick
LOCAL wy%,i%,r%
pb%!0=pane% : SYS "Wimp_GetWindowState",,pb%
wy%=b%!4-(pb%!16-pb%!24)
r%=-1
IF rows%>0 THEN FOR i%=0 TO rows%-1 : IF wy%>=rowy%(i%)-10 AND wy%<rowy%(i%)-10+RH% THEN r%=i%
IF rows%>0 THEN NEXT
IF r%<0 OR r%>=400 THEN ENDPROC
IF tab%=1 AND rowh%(r%)>0 AND (b%!8 AND 5)<>0 THEN PROCdetopen(rowh%(r%)-1)
IF tab%=2 AND rowh%(r%)<>0 AND b%!8=2 THEN PROCprimenu(rowh%(r%),b%!0,b%!4)
ENDPROC

DEF PROCprimenu(h%,x%,y%)
LOCAL i%,p%,v%,cur%,f%,n%
IF lvl%<16 THEN ENDPROC
SYS "XMWC_ReadThread",h%,rt%,512 TO n% ;f% : IF f% AND 1 THEN ENDPROC
IF rt%!12>=3 AND rt%!12<=5 THEN ENDPROC : REM it has ended
menuth%=h% : menub%=rt%!40 : cur%=0
SYS "XMWC_SetPriority",h%,&80000000 TO cur% ;f% : IF f% AND 1 THEN ENDPROC
$pm%="Priority" : pm%?12=7 : pm%?13=2 : pm%?14=7 : pm%?15=0
pm%!16=340 : pm%!20=44 : pm%!24=0
FOR i%=0 TO 4
  p%=pm%+28+i%*24
  v%=VAL(MID$("+8+4 0-4-8",i%*2+1,2))
  p%!0=0 : IF v%=cur% THEN p%!0=1
  IF i%=4 THEN p%!0=p%!0 OR &80
  p%!4=-1 : p%!8=&07000121 : p%!12=pmt%+i%*40 : p%!16=-1 : p%!20=40
NEXT
curmenu%=2
SYS "Wimp_CreateMenu",,pm%,x%-64,y%
ENDPROC

REM a task's details: open (or switch) the window to task j% of the Tasks list
DEF PROCdetopen(j%)
IF j%<0 OR j%>=nx% THEN ENDPROC
dh%=xh%(j%) : dname$=xn$(j%)
$dtl%=LEFT$("Task: "+dname$,70)
dblk%!0=dwin% : SYS "Wimp_GetWindowState",,dblk%
dblk%!28=-1 : SYS "Wimp_OpenWindow",,dblk%
SYS "Wimp_ForceRedraw",dwin%,&4B534154,3
SYS "Wimp_ForceRedraw",dwin%,0,-2000,DW%,0
dopen%=TRUE : IF nd%=0 OR tab%=1 THEN PROCmem : PROCmerge
ENDPROC

DEF FNlc(a$)
LOCAL i%,c%,z$ : z$=""
IF a$="" THEN =""
FOR i%=1 TO LEN a$ : c%=ASC MID$(a$,i%,1) : IF c%>=65 AND c%<=90 THEN c%+=32
z$+=CHR$c% : NEXT
=z$

REM the details window: what RISC OS and MWC know about one task
DEF PROCdrawdet(ox%,oy%)
LOCAL j%,i%,y%,n%,h%,k$,d$,o%,dth%,ga%
bg%=&DDDDDD00
PROCbox(ox%,oy%-dext%-400,DW%,dext%+400,221,221,221)
rx%=ox%+DW%-16
j%=-1
IF nx%>0 THEN FOR i%=0 TO nx%-1 : IF (xh%(i%) AND &FFFF)=(dh% AND &FFFF) AND xn$(i%)=dname$ THEN j%=i%
IF nx%>0 THEN NEXT
PROCt(fbig%,0,0,0,ox%+24,oy%-48,dname$)
IF j%<0 THEN PROCtg(ox%+24,oy%-90,"This task has ended.") : dconH%=300 : ENDPROC
PROCgroup(ox%+16,oy%-76,DW%-32,190,"Task")
PROCtg(ox%+32,oy%-120,"Wimp handle") : PROCtx(ox%+220,oy%-120,"&"+STR$~xh%(j%))
PROCtg(ox%+500,oy%-120,"Memory (slot)") : IF xm(j%)>0 THEN PROCtx(ox%+700,oy%-120,FNmb(xm(j%))) ELSE PROCtg(ox%+700,oy%-120,"-")
PROCtg(ox%+32,oy%-154,"Core 0 now") : IF xc0(j%)>=0 THEN PROCtx(ox%+220,oy%-154,FNf1(xc0(j%))+"%") ELSE PROCtg(ox%+220,oy%-154,"-")
PROCtg(ox%+500,oy%-154,"Core 0 time") : IF xt0(j%)>=0 THEN PROCtx(ox%+700,oy%-154,FNtime(xt0(j%))) ELSE PROCtg(ox%+700,oy%-154,"-")
PROCtg(ox%+32,oy%-188,"Workers now") : PROCtx(ox%+220,oy%-188,FNf1(xw(j%))+"%,  "+STR$xth%(j%)+" threads live")
PROCtg(ox%+500,oy%-188,"Worker time") : PROCtx(ox%+700,oy%-188,FNtime(xtw(j%)))
PROCtg(ox%+32,oy%-222,"Wimp polls") : IF xpr(j%)>=0 THEN PROCtx(ox%+220,oy%-222,STR$INT(xpr(j%)+0.5)+" a second") ELSE PROCtg(ox%+220,oy%-222,"-")
REM its threads on the worker cores
y%=oy%-300 : n%=0
IF nt%>0 THEN FOR i%=0 TO nt%-1 : IF twi%(i%)<>0 AND (twi%(i%) AND &FFFF)=(dh% AND &FFFF) THEN n%+=1
IF nt%>0 THEN NEXT
h%=n%*RH%+70 : IF n%=0 THEN h%=80
dth%=h%
PROCgroup(ox%+16,y%,DW%-32,h%,"Threads on the worker cores")
IF n%=0 THEN
  PROCtg(ox%+32,y%-48,"None")
ELSE
  PROCth(ox%+32,y%-44,"Name") : PROCth(ox%+300,y%-44,"Handle") : PROCth(ox%+464,y%-44,"Prio")
  PROCth(ox%+530,y%-44,"Core") : PROCth(ox%+600,y%-44,"State") : PROCth(ox%+760,y%-44,"CPU") : PROCth(ox%+840,y%-44,"Time")
  y%-=78
  FOR i%=0 TO nt%-1
    IF twi%(i%)<>0 AND (twi%(i%) AND &FFFF)=(dh% AND &FFFF) THEN
      PROCcell(fm%,0,0,0,ox%+32,y%,FNthr(i%),ox%+300)
      PROCcell(fc%,85,85,85,ox%+300,y%,"&"+STR$~th%(i%),ox%+464)
      PROCprio(ox%+464,y%,i%)
      IF tco%(i%)>=1 THEN PROCtx(ox%+530,y%,STR$tco%(i%)) ELSE PROCtg(ox%+530,y%,"-")
      PROCcell(fm%,0,0,0,ox%+600,y%,FNstate(tst%(i%)),ox%+760)
      PROCtx(ox%+760,y%,STR$INT(tcpu(i%)+0.5)+"%") : PROCtx(ox%+840,y%,FNtime(tt(i%)/fr))
      y%-=RH%
    ENDIF
  NEXT
ENDIF
y%=oy%-300-dth%-40 : ga%=y%
REM dynamic areas whose name has the task's (RISC OS doesn't record who made one)
k$=FNlc(dname$) : IF LEFT$(k$,1)="!" THEN k$=MID$(k$,2)
i%=INSTR(k$," ") : IF i%>0 THEN k$=LEFT$(k$,i%-1)
n%=0
IF LEN k$>=3 AND nd%>0 THEN
  FOR i%=0 TO nd%-1
    IF dln$(i%)<>dn$(i%) THEN dln$(i%)=dn$(i%) : dlo$(i%)=FNlc(dn$(i%))
    IF n%<12 THEN IF INSTR(dlo$(i%),k$)>0 THEN dm%(n%)=i% : n%+=1
  NEXT
ENDIF
h%=n%*RH%+70 : IF n%=0 THEN h%=80
PROCgroup(ox%+16,y%,DW%-32,h%,"Dynamic areas named like it")
IF n%=0 THEN
  PROCtg(ox%+32,y%-48,"None found")
ELSE
  y%-=48
  FOR o%=0 TO n%-1
    i%=dm%(o%)
    PROCcell(fm%,0,0,0,ox%+32,y%,dn$(i%),ox%+600) : PROCtx(ox%+600,y%,FNmb(ds(i%))) : y%-=RH%
  NEXT
ENDIF
y%=ga%-h%-36
PROCtg(ox%+24,y%,"RISC OS doesn't record which task opened a file or made a dynamic area,")
PROCtg(ox%+24,y%-34,"so its open files can't be listed, and these areas are matched by name.")
dconH%=oy%-y%+34+30
ENDPROC

REM ---- drawing ----
REM No flicker: the window's picture is drawn off the screen, into a sprite
REM the size of the visible area, then put on the screen in one go.
DEF PROCbufinit
spw%=640 : sph%=1150
spz%=spw%*sph%*4+256
DIM spa% spz%
PROCbufmake
ENDPROC

REM the sprite, for the mode as it is now (at the start, and after a change)
DEF PROCbufmake
LOCAL l2%,xe%,ye%,ty%,f%
buf%=FALSE
SYS "OS_ReadModeVariable",-1,9 TO ,,l2%
SYS "OS_ReadModeVariable",-1,4 TO ,,xe%
SYS "OS_ReadModeVariable",-1,5 TO ,,ye%
IF l2%=5 THEN ty%=6 ELSE IF l2%=4 THEN ty%=5 ELSE ENDPROC
spx%=xe% : spy%=ye%
!spa%=spz% : spa%!8=16
SYS "OS_SpriteOp",256+9,spa%
SYS "XOS_SpriteOp",256+15,spa%,"buf",0,spw%,sph%,(ty%<<27)+((180>>ye%)<<14)+((180>>xe%)<<1)+1 TO ;f%
IF (f% AND 1)=0 THEN buf%=TRUE
ENDPROC

DEF PROCupdate
IF open% THEN PROCupd(win%) : IF popen% THEN PROCpaneext : PROCupd(pane%)
IF dopen% THEN PROCupd(dwin%) : PROCdetext
ENDPROC

DEF PROCupd(w%)
LOCAL more%,ok%
ok%=FNrender(w%)
b%!0=w% : b%!4=0 : b%!8=-20000 : b%!12=4000 : b%!16=0
SYS "Wimp_UpdateWindow",,b% TO more%
PROCpaint(more%,ok%,w%)
ENDPROC

DEF PROCredraw
LOCAL more%,ok%,w%
w%=b%!0
ok%=FNrender(w%)
b%!0=w%
SYS "Wimp_RedrawWindow",,b% TO more%
PROCpaint(more%,ok%,w%)
ENDPROC

REM draw the visible part of the window into the sprite (before the Wimp's
REM redraw starts, so the graphics window it sets isn't disturbed)
DEF FNrender(w%)
LOCAL ox%,oy%,vx%,vy%,vw%,vh%,s0%,s1%,s2%,s3%
IF NOT buf% THEN =FALSE
gw%!0=w% : SYS "Wimp_GetWindowState",,gw%
vx%=gw%!4 : vy%=gw%!8 : vw%=gw%!12-vx% : vh%=gw%!16-vy%
IF w%=win% THEN visH%=vh%
IF (vw%>>spx%)>spw% OR (vh%>>spy%)>sph% THEN =FALSE
ox%=vx%-gw%!20 : oy%=gw%!16-gw%!24
SYS "OS_SpriteOp",256+60,spa%,"buf",0 TO s0%,s1%,s2%,s3%
vlo%=0 : vhi%=vh%
PROCdrawany(w%,ox%-vx%,oy%-vy%)
SYS "OS_SpriteOp",s0%,s1%,s2%,s3%
=TRUE

DEF PROCdrawany(w%,ox%,oy%)
IF w%=win% THEN PROCdraw(ox%,oy%)
IF w%=pane% THEN PROCdrawpane(ox%,oy%)
IF w%=dwin% THEN PROCdrawdet(ox%,oy%)
ENDPROC

REM b% holds the redraw block: the visible area at 4-16, scroll at 20, 24
DEF PROCpaint(more%,ok%,w%)
LOCAL ox%,oy%
ox%=b%!4-b%!20 : oy%=b%!16-b%!24
WHILE more%
  vlo%=b%!32 : vhi%=b%!40
  IF ok% THEN SYS "OS_SpriteOp",256+34,spa%,"buf",b%!4,b%!8,0 ELSE PROCdrawany(w%,ox%,oy%)
  SYS "Wimp_GetRectangle",,b% TO more%
ENDWHILE
ENDPROC

DEF PROCcol(r%,g%,b2%)
SYS "ColourTrans_SetGCOL",(b2%<<24)+(g%<<16)+(r%<<8),,,0,0
ENDPROC

REM text in an outline font, over background colour bg% (for its anti-aliasing)
DEF PROCt(f%,r%,g%,b2%,x%,y%,t$)
IF rx%>x% THEN t$=FNfit(f%,t$,rx%-x%)
SYS "ColourTrans_SetFontColours",f%,bg%,(b2%<<24)+(g%<<16)+(r%<<8),14
SYS "Font_Paint",f%,t$,&10,x%,y%
ENDPROC

REM black text in the desktop font
DEF PROCtx(x%,y%,t$) : PROCt(fm%,0,0,0,x%,y%,t$) : ENDPROC
REM grey text (labels)
DEF PROCtg(x%,y%,t$) : PROCt(fm%,85,85,85,x%,y%,t$) : ENDPROC

DEF PROCbox(x%,y%,w%,h%,r%,g%,b2%)
PROCcol(r%,g%,b2%) : RECTANGLE FILL x%,y%,w%,h%
ENDPROC

REM RISC OS 3D edges: raised (in%=FALSE) or sunk (in%=TRUE)
DEF PROCbevel(x%,y%,w%,h%,in%)
IF in% THEN PROCcol(119,119,119) ELSE PROCcol(255,255,255)
RECTANGLE FILL x%,y%+h%-2,w%,2 : RECTANGLE FILL x%,y%,2,h%
IF in% THEN PROCcol(255,255,255) ELSE PROCcol(119,119,119)
RECTANGLE FILL x%,y%,w%,2 : RECTANGLE FILL x%+w%-2,y%,2,h%
ENDPROC

REM a white well, sunk
DEF PROCwell(x%,y%,w%,h%)
PROCbox(x%,y%,w%,h%,255,255,255) : PROCbevel(x%-2,y%-2,w%+4,h%+4,TRUE)
ENDPROC

REM a group box: a groove, with its title over the top edge
DEF PROCgroup(x%,y%,w%,h%,t$)
LOCAL tw%
PROCcol(153,153,153) : RECTANGLE x%,y%-h%,w%,h%
PROCcol(255,255,255) : RECTANGLE x%+2,y%-h%-2,w%,h%
tw%=FNwidth(fb%,t$)
PROCbox(x%+12,y%-12,tw%+20,26,221,221,221)
bg%=&DDDDDD00 : PROCt(fb%,0,0,0,x%+22,y%-7,t$)
ENDPROC

REM a button: raised, or pressed in (the chosen tab)
DEF PROCbutton(x%,y%,w%,h%,t$,sel%)
IF sel% THEN PROCbox(x%,y%,w%,h%,187,187,187) ELSE PROCbox(x%,y%,w%,h%,221,221,221)
PROCbevel(x%,y%,w%,h%,sel%)
IF sel% THEN bg%=&BBBBBB00 ELSE bg%=&DDDDDD00
PROCt(fb%,0,0,0,x%+(w%-FNwidth(fb%,t$)) DIV 2,y%+h% DIV 2-6,t$)
bg%=&DDDDDD00
ENDPROC

REM t$, cut to fit w% OS units (with "..." when it's cut)
DEF FNfit(f%,t$,w%)
LOCAL n%,tw%
tw%=FNwidth(f%,t$)
IF tw%<=w% THEN =t$
n%=LEN t$*w% DIV tw%
WHILE n%>0 AND FNwidth(f%,LEFT$(t$,n%)+"...")>w% : n%-=1 : ENDWHILE
IF n%<=0 THEN =""
=LEFT$(t$,n%)+"..."

REM a table cell: text that stops before the next column (r%: its x)
DEF PROCcell(f%,r%,g%,b2%,x%,y%,t$,e%)
LOCAL o%
o%=rx% : rx%=e%-12 : PROCt(f%,r%,g%,b2%,x%,y%,t$) : rx%=o%
ENDPROC

DEF FNwidth(f%,t$)
LOCAL w%
SYS "Font_ScanString",f%,t$,&100,&7FFFFFFF,&7FFFFFFF TO ,,,w%
SYS "Font_ConverttoOS",,w%,0 TO ,w%
=w%

REM a Task Manager style bar in a well: filled to pc%
DEF PROCbar(x%,y%,w%,h%,pc,r%,g%,b2%)
LOCAL f%
PROCwell(x%,y%,w%,h%)
f%=INT((w%-4)*pc/100+0.5) : IF f%>w%-4 THEN f%=w%-4
IF f%>0 THEN PROCbox(x%+2,y%+2,f%,h%-4,r%,g%,b2%)
ENDPROC

REM MWC isn't loaded: what's missing, looked for once
DEF PROCnomwc(x%,y%)
LOCAL t%,f%
IF hint%=0 THEN hint%=2 : SYS "XOS_File",17,"<Boot$Dir>.Resources.!Cores.Modules.Pi4" TO t% ;f% : IF (f% AND 1)<>0 OR t%=0 THEN hint%=1
PROCtx(x%,y%,msg$)
IF RIGHT$(msg$,6)<>"loaded" THEN ENDPROC
IF hint%=1 THEN PROCtx(x%,y%-44,"Its modules aren't in !Boot.Resources.!Cores. Please copy the !Cores") : PROCtx(x%,y%-80,"from MWC's Resources folder to !Boot.Resources, then restart.")
IF hint%=2 THEN PROCtx(x%,y%-44,"Its modules are there, but weren't loaded at start-up. Please copy the new") : PROCtx(x%,y%-80,"PreDesk-MWC to !Boot.Choices.Boot.PreDesk, over any old one, then restart.")
IF hint%=2 THEN PROCtx(x%,y%-124,"If it's there already, MWC can't run on this machine.")
PROCtg(x%,y%-168,"(To restart an ARMX6, switch it off and on.)")
ENDPROC

DEF PROCdraw(ox%,oy%)
bg%=&DDDDDD00
PROCbox(ox%,oy%-3200,W%,3200,221,221,221)
PROCbutton(ox%+16,oy%-56,140,44,"Resources",tab%=0)
PROCbutton(ox%+162,oy%-56,100,44,"Tasks",tab%=1)
PROCbutton(ox%+268,oy%-56,120,44,"Threads",tab%=2)
PROCbutton(ox%+394,oy%-56,120,44,"Memory",tab%=3)
rx%=ox%+W%-16
IF mwc% THEN PROCtg(ox%+560,oy%-42,"MWC "+FNver+",  "+STR$nwall%+" worker cores"+FNshown) ELSE PROCtg(ox%+560,oy%-42,"MWC isn't loaded")
IF tab%=3 THEN PROCmemory(ox%,oy%) : ENDPROC
IF NOT mwc% THEN PROCnomwc(ox%+24,oy%-100) : conH%=300 : ENDPROC
IF tab%=0 THEN PROCresources(ox%,oy%)
IF tab%=1 THEN PROCtasks(ox%,oy%)
IF tab%=2 THEN PROCthreads(ox%,oy%)
ENDPROC

DEF FNshown
IF nwall%>nw% THEN ="  ("+STR$nw%+" shown)"
=""

DEF FNver
IF ver%<=0 THEN ="?"
=STR$(ver% DIV 100)+"."+RIGHT$("0"+STR$(ver% MOD 100),2)

REM the Resources tab
DEF PROCresources(ox%,oy%)
LOCAL gx%,gy%,gw%,gh%,c%,c1%,i%,k%,x%,y%,v,h%
PROCgroup(ox%+16,oy%-76,W%-32,FNrestop-92,"CPU, the last 60 seconds")
gx%=ox%+32 : gw%=1060 : gh%=180 : gy%=oy%-110-gh%
PROCwell(gx%,gy%,gw%,gh%)
FOR i%=1 TO 3 : PROCbox(gx%,gy%+gh%*i%/4,gw%,2,221,221,221) : NEXT
FOR i%=1 TO 5 : PROCbox(gx%+gw%*i%/6,gy%,2,gh%,231,231,231) : NEXT
FOR i%=0 TO 4 STEP 2 : PROCtg(gx%+gw%+12,gy%+gh%*i%/4-6,STR$(i%*25)+"%") : NEXT
PROCtg(gx%,gy%-28,"60 s") : PROCtg(gx%+gw%/2-12,gy%-28,"30") : PROCtg(gx%+gw%-10,gy%-28,"0")
IF c0ok% THEN c1%=0 ELSE c1%=1
IF hn%>1 THEN
  FOR c%=c1% TO nw%
    PROCcol(cr%(c%),cg%(c%),cb%(c%))
    FOR k%=0 TO 2 STEP 2
      FOR i%=0 TO hn%-1
        v=hist(c%,(hp%-hn%+i%+HN%) MOD HN%)
        x%=gx%+gw%-(hn%-1-i%)*gw%/(HN%-1) : y%=gy%+2+k%+v*(gh%-6)/100
        IF i%=0 THEN MOVE x%,y% ELSE DRAW x%,y%
      NEXT
    NEXT
  NEXT
ENDIF
REM the key, for up to four workers: small cards show their colours themselves
y%=gy%-64
IF nw%<=3 THEN
  FOR c%=0 TO nw% : PROCkey(ox%+32+c%*228,y%,c%) : NEXT
ENDIF
REM the cards: here if they fit, else in the pane, in a sunk frame
h%=FNresH : y%=oy%-h%+286
IF FNrespane THEN PROCbevel(ox%+16,y%+16,W%-32,h%-286-16-FNrestop+8,TRUE) ELSE IF nw%>3 THEN PROCcards(ox%+16,oy%-FNrestop,283,12) ELSE PROCcards(ox%+16,oy%-FNrestop,576,16)
REM and at the bottom, always
PROCsystem(ox%+16,y%-8)
PROCmemgroup(ox%+16,y%-120)
conH%=FNrestop+FNcardsh+286
ENDPROC

DEF PROCkey(x%,y%,c%)
PROCbox(x%,y%-2,28,20,cr%(c%),cg%(c%),cb%(c%)) : PROCbevel(x%,y%-2,28,20,TRUE)
IF c%=0 AND NOT c0ok% THEN PROCtx(x%+38,y%,"Core 0  ?") ELSE PROCtx(x%+38,y%,"Core "+STR$c%+"  "+FNf1(FNload(c%))+"%")
ENDPROC

REM (0.6.3) the Resources tab, from the top: the history, FNrestop high; the
REM cards, FNcardsh (two to a row, or four small ones); MWC and Memory, 286
DEF FNrestop
IF nw%>3 THEN =360
=392
DEF FNcardsh
IF nw%>3 THEN =(nw% DIV 4+1)*126
=(nw% DIV 2+1)*162

REM the tab's height: the window's, but always room for one row of cards
DEF FNresH
LOCAL h%
h%=FNrestop+286+190 : IF nw%>3 THEN h%-=44
IF nw%<2 THEN h%=FNrestop+286+162
IF visH%>h% THEN h%=visH%
=h%

REM TRUE if the cards don't all fit, so they scroll in the pane
DEF FNrespane
IF NOT mwc% THEN =FALSE
=FNrestop+FNcardsh+286>FNresH

REM a card per core, each cw% wide; only the ones in view are drawn
DEF PROCcards(x0%,y%,w%,g%)
LOCAL c%,x%,n%,p%
cw%=w% : n%=2 : p%=162 : IF nw%>3 THEN n%=4 : p%=126
FOR c%=0 TO nw%
  x%=x0%+(c% MOD n%)*(w%+g%)
  IF y%+20>=vlo% AND y%-154<=vhi% THEN
    IF nw%>3 THEN PROCsmall(x%,y%,c%) ELSE IF c%=0 THEN PROCcard0(x%,y%) ELSE PROCcard(x%,y%,c%)
  ENDIF
  IF c% MOD n%=n%-1 THEN y%-=p%
NEXT
ENDPROC

REM a small card: the load, what used the core most in the last second, and
REM its last minute
DEF PROCsmall(x%,y%,c%)
LOCAL o%,t$
o%=rx% : rx%=x%+cw%-10
PROCgroup(x%,y%,cw%,108,"Core "+STR$c%)
PROCbox(x%+46+FNwidth(fb%,"Core "+STR$c%),y%-6,16,14,cr%(c%),cg%(c%),cb%(c%))
bg%=&DDDDDD00
IF c%=0 AND NOT c0ok% THEN t$="?" ELSE t$=STR$INT(FNload(c%)+0.5)+"%"
PROCt(fb%,0,0,0,x%+12,y%-42,t$)
IF cfl%(c%) AND 2 THEN t$="STOPPED" ELSE t$=FNtopof(c%)
PROCtg(x%+88,y%-42,t$)
PROCsparkw(x%+(cw%-244) DIV 2,y%-96,c%,4,38)
rx%=o%
ENDPROC

REM the task that used core c% most in the last second ("" if none did)
DEF FNtopof(c%)
LOCAL k%,m,b$
m=0.5 : b$=""
IF c%=0 THEN
  IF nx%>0 THEN FOR k%=0 TO nx%-1 : IF xc0(k%)>m THEN m=xc0(k%) : b$=xn$(k%)
  IF nx%>0 THEN NEXT
ELSE
  IF nk%>0 THEN FOR k%=0 TO nk%-1 : IF ksh(k%,c%)>m THEN m=ksh(k%,c%) : b$=kn$(k%)
  IF nk%>0 THEN NEXT
  IF b$="" AND cur%(c%)<>0 THEN b$=FNtaskof(cur%(c%))
ENDIF
k%=INSTR(b$,"   (") : IF k%>0 THEN b$=LEFT$(b$,k%-1)
=b$

REM RAM as one bar, split: applications, RMA, other dynamic areas, the
REM system (kernel, HAL, the rest), free
DEF PROCmemgroup(x%,y%)
LOCAL bx%,bw%
PROCgroup(x%,y%,W%-32,150,"Memory")
IF totalmem<=0 THEN PROCtg(x%+16,y%-50,"The amount of RAM can't be read here") : ENDPROC
bx%=x%+16 : bw%=W%-64
PROCwell(bx%,y%-56,bw%,24)
PROCmseg(bx%+2,y%-54,bw%-4,appmem,0)
PROCmseg(0,y%-54,bw%-4,rmamem,1)
PROCmseg(0,y%-54,bw%-4,damem,2)
PROCmseg(0,y%-54,bw%-4,sysmem,3)
PROCmkey(x%+16,y%-92,0,"Applications",appmem)
PROCmkey(x%+400,y%-92,1,"RMA",rmamem)
PROCmkey(x%+784,y%-92,2,"Dynamic areas",damem)
PROCmkey(x%+16,y%-126,3,"System, other",sysmem)
PROCmkey(x%+400,y%-126,4,"Free",freemem)
PROCtg(x%+784,y%-126,"Total") : PROCtx(x%+880,y%-126,FNmb(totalmem)+",  "+STR$INT((totalmem-freemem)*100/totalmem+0.5)+"% used")
ENDPROC

REM one part of the memory bar: from where the last stopped (x%=0), w% for all of RAM
DEF PROCmseg(x%,y%,w%,b,k%)
LOCAL n%
IF x%>0 THEN mx%=x%
n%=INT(w%*b/totalmem+0.5)
IF n%>0 THEN PROCbox(mx%,y%,n%,20,FNmr(k%),FNmg(k%),FNmbl(k%)) : mx%+=n%
ENDPROC

DEF PROCmkey(x%,y%,k%,t$,b)
PROCbox(x%,y%-2,28,20,FNmr(k%),FNmg(k%),FNmbl(k%)) : PROCbevel(x%,y%-2,28,20,TRUE)
PROCtg(x%+38,y%,t$) : PROCtx(x%+236,y%,FNmb(b))
ENDPROC

REM memory colours: applications green, RMA orange, dynamic areas blue,
REM system grey, free white
DEF FNmr(k%) =VAL(MID$("000238000153255",k%*3+1,3))
DEF FNmg(k%) =VAL(MID$("153119068153255",k%*3+1,3))
DEF FNmbl(k%) =VAL(MID$("000000153153255",k%*3+1,3))

REM a table: its well, from y% down h%, with a header bar
DEF PROCtable(ox%,y%,h%)
PROCwell(ox%+16,y%-h%,W%-32,h%)
PROCbox(ox%+18,y%-34,W%-36,32,221,221,221) : PROCbevel(ox%+18,y%-34,W%-36,32,FALSE)
bg%=&DDDDDD00
ENDPROC

DEF PROCth(x%,y%,t$) : PROCt(fb%,0,0,0,x%,y%,t$) : ENDPROC

REM the Memory tab: the bar, then every dynamic area, largest first
DEF PROCmemory(ox%,oy%)
LOCAL y%,h%
PROCmemgroup(ox%+16,oy%-76)
h%=visH%-240-16 : IF h%<80 THEN h%=80
y%=oy%-240
PROCtable(ox%,y%,h%)
PROCth(ox%+32,y%-24,"Dynamic area") : PROCth(ox%+520,y%-24,"Number")
PROCth(ox%+630,y%-24,"Size") : PROCth(ox%+980,y%-24,"Maximum")
bg%=&DDDDDD00
conH%=visH%
ENDPROC

REM (0.6) the Memory tab's list, in the pane: every dynamic area, largest
REM first. ox% is where the window's own columns start (the pane's left -18)
DEF PROCmemrows(ox%,y%)
LOCAL i%,big
big=1 : IF nd%>0 THEN big=ds(dso%(0)) : IF big<1 THEN big=1
IF nd%>0 THEN
  FOR i%=0 TO nd%-1
    curh%=0 : PROCrowbg(ox%,y%)
    IF vis% THEN PROCmemrow(ox%,y%,dso%(i%),big)
    y%-=RH%
  NEXT
ENDIF
ENDPROC

DEF PROCmemrow(ox%,y%,j%,big)
PROCcell(fm%,0,0,0,ox%+32,y%,dn$(j%),ox%+520)
IF dno%(j%)>=0 AND dno%(j%)<100000 THEN PROCtx(ox%+520,y%,STR$dno%(j%)) ELSE PROCcell(fc%,85,85,85,ox%+520,y%,"&"+STR$~dno%(j%),ox%+630)
PROCbar(ox%+630,y%-4,160,18,ds(j%)*100/big,FNmr(2),FNmg(2),FNmbl(2))
PROCcell(fm%,0,0,0,ox%+802,y%,FNmb(ds(j%)),ox%+980)
IF dm(j%)>=&7FFFFFFF THEN PROCtg(ox%+980,y%,"no limit") ELSE PROCtx(ox%+980,y%,FNmb(dm(j%)))
ENDPROC

DEF FNload(c%)
IF c%=0 THEN =100-idlep
=pct1(c%)

REM the sparkline: a bar a second (as RISC3D's frame-time graph)
DEF PROCspark(x%,y%,c%) : PROCsparkw(x%,y%,c%,6,48) : ENDPROC

REM s%: OS units a second; t%: how tall
DEF PROCsparkw(x%,y%,c%,s%,t%)
LOCAL i%,k%,v,w%
w%=5 : IF s%<6 THEN w%=s%-1
PROCwell(x%,y%,HN%*s%+4,t%)
IF hn%>0 THEN
  FOR i%=0 TO hn%-1
    v=hist(c%,(hp%-hn%+i%+HN%) MOD HN%)
    k%=INT(v*(t%-4)/100+0.5) : IF k%<2 THEN k%=2
    PROCbox(x%+2+(HN%-hn%+i%)*s%,y%+2,w%,k%,cr%(c%),cg%(c%),cb%(c%))
  NEXT
ENDIF
ENDPROC

DEF PROCcardtop(x%,y%,c%,t$)
LOCAL s%
PROCgroup(x%,y%,cw%,150,t$)
PROCbox(x%+16+FNwidth(fb%,t$)+30,y%-6,16,14,cr%(c%),cg%(c%),cb%(c%))
bg%=&DDDDDD00
PROCt(fbig%,0,0,0,x%+16,y%-62,FNf1(FNload(c%))+"%")
s%=cw%-372 : IF s%>196 THEN s%=196
PROCspark(x%+s%,y%-74,c%)
ENDPROC

DEF PROCcard(x%,y%,c%)
LOCAL t$,k%,s$,n%,o%
o%=rx% : rx%=x%+cw%-12
PROCcardtop(x%,y%,c%,"Core "+STR$c%)
IF cfl%(c%) AND 2 THEN t$="STOPPED (a core fault)" ELSE IF cur%(c%)<>0 THEN t$=FNtaskof(cur%(c%)) ELSE t$="idle"
PROCtg(x%+16,y%-104,"Running") : PROCtx(x%+170,y%-104,t$)
s$="" : n%=0
IF nk%>0 THEN
  FOR k%=0 TO nk%-1
    IF ksh(k%,c%)>=0.5 AND n%<3 THEN IF s$<>"" THEN s$+=",  "
    IF ksh(k%,c%)>=0.5 AND n%<3 THEN s$+=LEFT$(kn$(k%),20)+" "+STR$INT(ksh(k%,c%)+0.5)+"%" : n%+=1
  NEXT
ENDIF
IF s$="" THEN s$="nothing"
PROCtg(x%+16,y%-134,"Last second") : PROCtx(x%+170,y%-134,s$)
rx%=o%
ENDPROC

REM core 0: RISC OS, the desktop and every task's own code
DEF PROCcard0(x%,y%)
LOCAL i%,j%,n%,s$,b,o%
o%=rx% : rx%=x%+cw%-12
PROCcardtop(x%,y%,0,"Core 0")
IF NOT c0ok% THEN
  PROCtg(x%+16,y%-104,"RISC OS and the desktop run here.")
  PROCtg(x%+16,y%-134,"MWC 0.05 shows their tasks.")
  rx%=o% : ENDPROC
ENDIF
PROCtg(x%+16,y%-104,"Idle") : PROCtx(x%+170,y%-104,FNf1(idlep)+"%  (the Wimp, nothing to do)")
s$="" : n%=0
IF nx%>0 THEN
  FOR i%=0 TO nx%-1
    j%=xo%(i%)
    IF xc0(j%)>=0.5 AND n%<3 THEN IF s$<>"" THEN s$+=",  "
    IF xc0(j%)>=0.5 AND n%<3 THEN s$+=LEFT$(xn$(j%),20)+" "+STR$INT(xc0(j%)+0.5)+"%" : n%+=1
  NEXT
ENDIF
IF s$="" THEN s$="nothing busy"
PROCtg(x%+16,y%-134,"Last second") : PROCtx(x%+170,y%-134,s$)
rx%=o%
ENDPROC

DEF PROCsystem(x%,y%)
PROCgroup(x%,y%,W%-32,100,"MWC")
PROCtg(x%+16,y%-44,"Threads") : PROCtx(x%+136,y%-44,STR$live%+" live,  "+STR$made%+" made,  "+STR$nk%+" tasks;  "+STR$INT(fwdr+0.5)+" SWIs a second sent to core 0")
PROCtg(x%+16,y%-78,"Futexes") : PROCtx(x%+136,y%-78,STR$INT(waitr+0.5)+" sleeps and "+STR$INT(waker+0.5)+" wakes a second;  "+STR$FNu(st%!48)+" timeouts, "+STR$FNu(st%!36)+" faults in all")
ENDPROC

REM the Tasks tab: like the Task Manager, with each task's CPU on core 0 and
REM on the worker cores
DEF PROCtasks(ox%,oy%)
LOCAL y%,h%
h%=visH%-76-16-40 : IF h%<80 THEN h%=80
y%=oy%-76
PROCtable(ox%,y%,h%)
PROCth(ox%+32,y%-24,"Task") : PROCth(ox%+300,y%-24,"Memory")
PROCth(ox%+420,y%-24,"Core 0") : PROCth(ox%+560,y%-24,"Workers")
PROCth(ox%+690,y%-24,"Threads") : PROCth(ox%+800,y%-24,"Core 0 time")
PROCth(ox%+950,y%-24,"Worker time") : PROCth(ox%+1096,y%-24,"Polls")
bg%=&DDDDDD00
y%=oy%-76-h%-28
IF c0ok% THEN PROCtg(ox%+16,y%,"Click a task for its details.  Core 0: Wimp_Poll to Wimp_Poll.  Workers: 100% is one core.") ELSE PROCtg(ox%+16,y%,"Click a task for its details.  Core 0's columns need MWC 0.05.  Workers: 100% is one core.")
conH%=visH%
ENDPROC

REM (0.6) the Tasks tab's list, in the pane
DEF PROCtaskrows(ox%,y%)
LOCAL i%
IF nx%=0 THEN PROCtg(ox%+32,y%,"No tasks") : ENDPROC
FOR i%=0 TO nx%-1
  curh%=xo%(i%)+1 : PROCrowbg(ox%,y%)
  IF vis% THEN PROCtaskrow(ox%,y%,xo%(i%))
  y%-=RH%
NEXT
curh%=0
ENDPROC

DEF PROCtaskrow(ox%,y%,j%)
PROCcell(fm%,0,0,0,ox%+32,y%,xn$(j%),ox%+300)
IF xm(j%)>0 THEN PROCcell(fm%,0,0,0,ox%+300,y%,FNmb(xm(j%)),ox%+420)
IF xc0(j%)>=0 THEN PROCbar(ox%+420,y%-4,56,18,xc0(j%),cr%(0),cg%(0),cb%(0)) : PROCtx(ox%+484,y%,STR$INT(xc0(j%)+0.5)+"%")
IF xth%(j%)>0 THEN PROCbar(ox%+560,y%-4,56,18,xw(j%)/nw%,cr%(1),cg%(1),cb%(1)) : PROCtx(ox%+624,y%,STR$INT(xw(j%)+0.5)+"%")
IF xth%(j%)>0 THEN PROCtx(ox%+710,y%,STR$xth%(j%))
IF xt0(j%)>=0 THEN PROCtx(ox%+800,y%,FNtime(xt0(j%)))
IF xth%(j%)>0 THEN PROCtx(ox%+950,y%,FNtime(xtw(j%)))
IF xpr(j%)>=0 THEN PROCtx(ox%+1096,y%,STR$INT(xpr(j%)+0.5))
ENDPROC

REM the Threads tab: its heading; the list is in the pane
DEF PROCthreads(ox%,oy%)
LOCAL y%,h%
h%=visH%-76-16-40 : IF h%<80 THEN h%=80
y%=oy%-76
PROCtable(ox%,y%,h%)
PROCth(ox%+32,y%-24,"Name") : PROCth(ox%+360,y%-24,"Handle")
PROCth(ox%+520,y%-24,"Prio") : PROCth(ox%+584,y%-24,"Core")
PROCth(ox%+650,y%-24,"State") : PROCth(ox%+780,y%-24,"CPU")
PROCth(ox%+850,y%-24,"Time") : PROCth(ox%+930,y%-24,"Moves")
PROCth(ox%+1010,y%-24,"Cores")
bg%=&DDDDDD00
y%=oy%-76-h%-28
IF lvl%>=16 THEN PROCtg(ox%+16,y%,"Menu on a thread sets its priority: higher runs first, 0 is normal.") ELSE PROCtg(ox%+16,y%,"Priorities need MWC 1.17 (interface level 16).")
conH%=visH%
ENDPROC

REM (0.6) the Threads tab's list, in the pane: each task, its core-0
REM parents, and its threads as a tree
DEF PROCthreadrows(ox%,y%)
LOCAL k%,i%,j%,n%,tg%,found%
IF nk%=0 THEN PROCtg(ox%+32,y%,"No threads on the worker cores") : ENDPROC
FOR k%=0 TO nk%-1
  curh%=0 : PROCrowbg(ox%,y%)
  IF vis% THEN
    PROCtri(ox%+28,y%+6)
    PROCcell(fb%,0,0,0,ox%+52,y%,kn$(k%),ox%+584)
    PROCtg(ox%+584,y%,"0") : PROCtg(ox%+650,y%,STR$klive%(k%)+" threads")
    PROCtx(ox%+780,y%,STR$INT(kcpu(k%)+0.5)+"%") : PROCtx(ox%+850,y%,FNtime(ktot(k%)))
  ENDIF
  y%-=RH%
  n%=0
  FOR i%=0 TO nt%-1
    IF tid%(i%)=kid%(k%) AND ttop%(i%) THEN
      found%=FALSE : IF n%>0 THEN FOR j%=0 TO n%-1 : IF tagl%(j%)=ttag%(i%) THEN found%=TRUE
      IF n%>0 THEN NEXT
      IF NOT found% AND n%<16 THEN tagl%(n%)=ttag%(i%) : n%+=1
    ENDIF
  NEXT
  IF n%>0 THEN
    FOR j%=0 TO n%-1
      tg%=tagl%(j%)
      curh%=0 : PROCrowbg(ox%,y%)
      IF vis% THEN PROCtri(ox%+58,y%+6)
      IF vis% AND tg%<>0 THEN PROCcell(fm%,0,68,153,ox%+82,y%,"core-0 thread &"+STR$~tg%,ox%+584)
      IF vis% AND tg%=0 THEN PROCcell(fm%,0,68,153,ox%+82,y%,"core 0 (no parent given)",ox%+584)
      IF vis% THEN PROCtg(ox%+584,y%,"0") : PROCtg(ox%+650,y%,"on core 0")
      y%-=RH%
      FOR i%=0 TO nt%-1
        IF tid%(i%)=kid%(k%) AND ttag%(i%)=tg% THEN IF ttop%(i%) THEN PROCthrow(ox%,y%,i%,2)
      NEXT
    NEXT
  ENDIF
  y%-=8
NEXT
curh%=0
ENDPROC

REM the Threads tab's rows: each task, its core-0 parents, its threads
DEF FNthrows
LOCAL k%,i%,j%,n%,found%,r%
r%=nk%+nt%
IF nk%=0 OR nt%=0 THEN =r%
FOR k%=0 TO nk%-1
  n%=0
  FOR i%=0 TO nt%-1
    IF tid%(i%)=kid%(k%) AND ttop%(i%) THEN
      found%=FALSE : IF n%>0 THEN FOR j%=0 TO n%-1 : IF tagl%(j%)=ttag%(i%) THEN found%=TRUE
      IF n%>0 THEN NEXT
      IF NOT found% AND n%<16 THEN tagl%(n%)=ttag%(i%) : n%+=1
    ENDIF
  NEXT
  r%+=n%
NEXT
=r%

REM (0.6) a thread's priority: above normal in bold, normal in grey
DEF PROCprio(x%,y%,i%)
IF lvl%<16 THEN PROCtg(x%,y%,"-") : ENDPROC
IF tpri%(i%)>0 THEN PROCt(fb%,0,0,0,x%,y%,"+"+STR$tpri%(i%)) : ENDPROC
IF tpri%(i%)<0 THEN PROCtx(x%,y%,STR$tpri%(i%)) : ENDPROC
PROCtg(x%,y%,"0")
ENDPROC

REM a thread's row, then the threads it made (nested)
DEF PROCthrow(ox%,RETURN y%,i%,d%)
LOCAL j%
curh%=th%(i%) : PROCrowbg(ox%,y%) : curh%=0
IF vis% THEN PROCthrow1(ox%,y%,i%,d%)
y%-=RH%
IF d%<6 THEN
  FOR j%=0 TO nt%-1
    IF tpar%(j%)=th%(i%) THEN PROCthrow(ox%,y%,j%,d%+1)
  NEXT
ENDIF
ENDPROC

DEF PROCthrow1(ox%,y%,i%,d%)
LOCAL x%
x%=ox%+40+d%*30
PROCbox(x%-20,y%+6,12,2,153,153,153)
PROCbox(x%-20,y%+6,2,24,153,153,153)
PROCcell(fm%,0,0,0,x%,y%,FNthr(i%),ox%+360)
PROCcell(fc%,85,85,85,ox%+360,y%,"&"+STR$~th%(i%),ox%+520)
PROCprio(ox%+520,y%,i%)
IF tco%(i%)>=1 AND tco%(i%)<=NC% THEN PROCbox(ox%+584,y%-2,16,18,cr%(tco%(i%)),cg%(tco%(i%)),cb%(tco%(i%)))
IF tco%(i%)>=1 THEN PROCtx(ox%+608,y%,STR$tco%(i%)) ELSE PROCtg(ox%+584,y%,"-")
IF tst%(i%)=5 THEN PROCcell(fm%,221,0,0,ox%+650,y%,FNstate(tst%(i%)),ox%+780) ELSE PROCcell(fm%,0,0,0,ox%+650,y%,FNstate(tst%(i%)),ox%+780)
PROCtx(ox%+780,y%,STR$INT(tcpu(i%)+0.5)+"%")
PROCtx(ox%+850,y%,FNtime(tt(i%)/fr))
PROCtx(ox%+930,y%,STR$tmv%(i%))
PROCcoresplit(ox%+1010,y%-2,i%)
ENDPROC

REM made on core 0, or its aux parent has gone
DEF FNtop(i%)
LOCAL j%
IF tpar%(i%)=0 THEN =TRUE
FOR j%=0 TO nt%-1 : IF th%(j%)=tpar%(i%) THEN =FALSE
NEXT
=TRUE

REM time on each worker core, as a bar split in the cores' colours
DEF PROCcoresplit(x%,y%,i%)
LOCAL c%,t,w%,x2%
t=0 : FOR c%=1 TO nw% : t+=tct(i%,c%) : NEXT
PROCwell(x%,y%,96,16)
IF t<=0 THEN ENDPROC
x2%=x%
FOR c%=1 TO nw%
  w%=INT(96*tct(i%,c%)/t+0.5)
  IF w%>0 THEN PROCbox(x2%,y%,w%,16,cr%(c%),cg%(c%),cb%(c%)) : x2%+=w%
NEXT
ENDPROC

DEF PROCrowbg(ox%,y%)
IF rows%<400 THEN rowy%(rows%)=y%-poy% : rowh%(rows%)=curh%
rows%+=1
vis%=(y%-10<=vhi%) AND (y%-10+RH%>=vlo%)
IF NOT vis% THEN ENDPROC
IF rows% AND 1 THEN PROCbox(ox%+18,y%-10,W%-36,RH%,238,238,238) : bg%=&EEEEEE00 ELSE bg%=&FFFFFF00
ENDPROC

DEF PROCtri(x%,y%)
PROCcol(85,85,85)
MOVE x%,y%+8 : MOVE x%+16,y%+8 : PLOT 85,x%+8,y%-4
ENDPROC

DEF PROCerror
LOCAL e%
e%=b%+512 : !e%=ERR : $(e%+4)=REPORT$+" (line "+STR$ERL+")"
SYS "Wimp_ReportError",e%,2,"Cores"
SYS "Wimp_CloseDown"
END
ENDPROC
REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
