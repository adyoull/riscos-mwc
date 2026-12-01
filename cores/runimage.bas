REM !Cores 0.4: a system monitor for multicore RISC OS with MWC. It looks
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
REM Multicore project, 2026-12-01.
ON ERROR PROCerror : END
MAXT%=64 : HN%=60
DIM b% 1024, gw% 64, st% 2048, ttl% 64, mb% 64, rt% 256
DIM th%(MAXT%), tid%(MAXT%), twi%(MAXT%), tst%(MAXT%), tco%(MAXT%), tpar%(MAXT%), ttag%(MAXT%), tmv%(MAXT%), tborn%(MAXT%)
DIM tt(MAXT%), tct(MAXT%,4), tcpu(MAXT%), tn$(MAXT%), tdone%(MAXT%)
DIM ph%(MAXT%), pborn%(MAXT%), pt(MAXT%), pct(MAXT%,4)
DIM kid%(32), kwi%(32), klive%(32), kon%(32), kcpu(32), ktot(32), kn$(32), ksh(32,4)
DIM prevb(4), pct1(4), cur%(4), cfl%(4), hist(4,HN%), cr%(4), cg%(4), cb%(4)
DIM tagl%(16)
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
SYS "Wimp_Initialise",310,&4B534154,"Cores",0 TO ,task%
SYS "Font_FindFont",,"Homerton.Bold",12*16,12*16,0,0 TO fb%
SYS "Font_FindFont",,"Homerton.Medium",12*16,12*16,0,0 TO fm%
SYS "Font_FindFont",,"Corpus.Medium",11*16,11*16,0,0 TO fc%
SYS "Font_FindFont",,"Homerton.Bold",22*16,22*16,0,0 TO fbig%
idle0=0 : mwc%=FALSE : lvl%=0 : nw%=0 : nt%=0 : nk%=0 : pn%=0 : prevnow=0 : msg$="" : fwdr=0 : waitr=0 : waker=0 : live%=0 : made%=0 : prevfwd=0 : prevwait=0 : prevwake=0 : hp%=0 : hn%=0 : ver%=0 : fr=1
tab%=0 : rows%=0 : visH%=1600 : sized%=FALSE : nm%=0 : nd%=0 : mp%=0 : mn%=0 : conH%=1600 : ext%=0 : rx%=0 : totalmem=0 : freemem=0 : appmem=0 : rmamem=0 : damem=0 : sysmem=0 : nc0%=0 : nq0%=0 : c0cur%=0 : idlep=0 : c0ok%=FALSE : nx%=0
PROCbufinit
PROCmeminit
PROCiconbar
PROCwindow
PROCmenu
open%=FALSE : quit%=FALSE
SYS "OS_ReadMonotonicTime" TO next%
REPEAT
  SYS "Wimp_PollIdle",0,b%,next% TO r%
  CASE r% OF
  WHEN 0 : PROCnull
  WHEN 1 : PROCredraw
  WHEN 2 : SYS "Wimp_OpenWindow",,b%
  WHEN 3 : SYS "Wimp_CloseWindow",,b% : open%=FALSE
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
IF open% THEN PROCmem : PROCsample : PROCupdate : PROCextent
ENDPROC

DEF PROCmsg
IF b%!16=0 THEN quit%=TRUE
ENDPROC

DEF PROCiconbar
b%!0=-1 : b%!4=0 : b%!8=0 : b%!12=68 : b%!16=68 : b%!20=&3002
$(b%+24)="!cores"
SYS "Wimp_CreateIcon",,b% TO ibar%
ENDPROC

DEF PROCwindow
$ttl%="Cores"
b%!0=160 : b%!4=180 : b%!8=160+1780 : b%!12=180+1880 : b%!16=0 : b%!20=0 : b%!24=-1
b%!28=&BF000002
b%?32=7 : b%?33=2 : b%?34=7 : b%?35=1 : b%?36=3 : b%?37=1 : b%?38=12 : b%?39=0
b%!40=0 : b%!44=-3200 : b%!48=1780 : b%!52=0
b%!56=&119 : b%!60=&3000 : b%!64=1 : b%!68=1780+(300<<16)
b%!72=ttl% : b%!76=-1 : b%!80=64 : b%!84=0
SYS "Wimp_CreateWindow",,b% TO win%
ENDPROC

DEF PROCmenu
$mb%="Cores" : mb%?12=7 : mb%?13=2 : mb%?14=7 : mb%?15=0
mb%!16=160 : mb%!20=44 : mb%!24=0
mb%!28=&80 : mb%!32=-1 : mb%!36=&07000021 : $(mb%+40)="Quit"
ENDPROC

DEF PROCclick
LOCAL x%,y%,ok%
IF b%!12=-2 THEN
  IF b%!8=2 THEN SYS "Wimp_CreateMenu",,mb%,b%!0-64,96+44 ELSE PROCopen
  ENDPROC
ENDIF
IF b%!12<>win% THEN ENDPROC
x%=b%!0 : y%=b%!4
b%!0=win% : SYS "Wimp_GetWindowState",,b%
x%-=b%!4-b%!20 : y%-=b%!16-b%!24
IF y%>-80 AND y%<-16 THEN
  IF x%>=24 AND x%<244 THEN tab%=0
  IF x%>=252 AND x%<432 THEN tab%=1
  IF x%>=440 AND x%<640 THEN tab%=2
  IF x%>=648 AND x%<848 THEN tab%=3
  SYS "Wimp_ForceRedraw",win%,0,-3200,1780,0
  ok%=FNrender : PROCextent
ENDIF
ENDPROC

DEF PROCopen
LOCAL ok%
b%!0=win% : SYS "Wimp_GetWindowState",,b%
b%!28=-1 : SYS "Wimp_OpenWindow",,b%
open%=TRUE : PROCmem : PROCsample : ok%=FNrender
IF NOT sized% AND tab%=0 THEN PROCfit : sized%=TRUE
PROCextent
ENDPROC

REM the first time it opens: as tall as the Resources tab (which then has no
REM spare space); after that the window keeps whatever size it's given
DEF PROCfit
LOCAL h%
h%=conH%
blk%!0=0 : blk%!4=-h% : blk%!8=1780 : blk%!12=0
SYS "Wimp_SetExtent",win%,blk%
gw%!0=win% : SYS "Wimp_GetWindowState",,gw%
gw%!8=gw%!16-h% : IF gw%!8<140 THEN gw%!8=140
gw%!24=0 : SYS "Wimp_OpenWindow",,gw%
visH%=gw%!16-gw%!8 : ext%=h%
ENDPROC

DEF PROCmenusel
IF b%!0=0 THEN quit%=TRUE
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
SYS "XMWC_ReadStats",st%,2048 TO n% ;f%
IF (f% AND 1)<>0 OR n%>2048 THEN mwc%=FALSE : msg$="MWC 0.03 or later isn't loaded" : ENDPROC
IF st%!0<2 THEN mwc%=FALSE : msg$="This MWC is too old (interface level 2 needed)" : ENDPROC
SYS "XMWC_Info" TO ver% ;f%
mwc%=TRUE : lvl%=st%!0 : nw%=st%!4 : fr=st%!8 : now=FNu64(st%+12)
IF nw%>4 THEN nw%=4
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
    IF j%>=0 AND dt>0 THEN FOR c%=1 TO nw% : ksh(k%,c%)+=(tct(i%,c%)-pct(j%,c%))*100/dt : NEXT
  ENDIF
NEXT
REM keep this sample
FOR i%=0 TO nt%-1 : ph%(i%)=th%(i%) : pborn%(i%)=tborn%(i%) : pt(i%)=tt(i%) : FOR c%=1 TO nw% : pct(i%,c%)=tct(i%,c%) : NEXT : NEXT
ENDIF
pn%=nt% : prevnow=now
PROCmerge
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
  FOR i%=0 TO nx%-1 : xo%(i%)=i% : xk(i%)=INT(FNtot(i%)*10+0.5)*1E7+FNpos(xm(i%)/1024) : NEXT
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
  FOR i%=0 TO nd%-1
    IF dno%(i%)=1 THEN rmamem=ds(i%)
    IF dno%(i%)<>6 AND dno%(i%)<>1 THEN damem+=ds(i%)
    dso%(i%)=i%
  NEXT
  REPEAT
    done%=TRUE
    IF nd%>1 THEN FOR i%=0 TO nd%-2 : IF ds(dso%(i%))<ds(dso%(i%+1)) THEN t%=dso%(i%) : dso%(i%)=dso%(i%+1) : dso%(i%+1)=t% : done%=FALSE
    IF nd%>1 THEN NEXT
  UNTIL done%
ENDIF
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
h%=conH% : IF h%<visH% THEN h%=visH%
IF h%=ext% THEN ENDPROC
ext%=h%
blk%!0=0 : blk%!4=-h% : blk%!8=1780 : blk%!12=0
SYS "Wimp_SetExtent",win%,blk%
IF gw%!32 AND (1<<16) THEN SYS "Wimp_OpenWindow",,gw%
ENDPROC

REM one thread's details: MWC_ReadThread (level 3), or what EnumThreads gave
DEF PROCreadth(i%)
LOCAL n%,f%,c%
tpar%(i%)=0 : ttag%(i%)=0 : tn$(i%)="" : tborn%(i%)=0
FOR c%=1 TO 4 : tct(i%,c%)=0 : NEXT
IF lvl%>=3 THEN
  SYS "XMWC_ReadThread",th%(i%),rt%,256 TO n% ;f%
  IF (f% AND 1)=0 AND n%<=256 THEN
    tst%(i%)=rt%!12 : tco%(i%)=rt%!16 : tpar%(i%)=rt%!20 : ttag%(i%)=rt%!24
    tt(i%)=FNu64(rt%+32) : tborn%(i%)=rt%!40 : tmv%(i%)=rt%!48 : tn$(i%)=FNz(rt%+64)
    FOR c%=1 TO nw% : tct(i%,c%)=FNu64(rt%+80+(c%-1)*8) : NEXT
  ENDIF
ENDIF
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

REM ---- drawing ----
REM No flicker: the window's picture is drawn off the screen, into a sprite
REM the size of the visible area, then put on the screen in one go.
DEF PROCbufinit
LOCAL l2%,xe%,ye%,ty%,sz%
buf%=FALSE
SYS "OS_ReadModeVariable",-1,9 TO ,,l2%
SYS "OS_ReadModeVariable",-1,4 TO ,,xe%
SYS "OS_ReadModeVariable",-1,5 TO ,,ye%
IF l2%=5 THEN ty%=6 ELSE IF l2%=4 THEN ty%=5 ELSE ENDPROC
spw%=960 : sph%=1150 : spx%=xe% : spy%=ye%
sz%=spw%*sph%*(2^(l2%-3))+256
DIM spa% sz%
!spa%=sz% : spa%!8=16
SYS "OS_SpriteOp",256+9,spa%
SYS "XOS_SpriteOp",256+15,spa%,"buf",0,spw%,sph%,(ty%<<27)+((180>>ye%)<<14)+((180>>xe%)<<1)+1 TO ;f%
IF (f% AND 1)=0 THEN buf%=TRUE
ENDPROC

DEF PROCupdate
LOCAL more%,ok%
ok%=FNrender
b%!0=win% : b%!4=0 : b%!8=-3200 : b%!12=1780 : b%!16=0
SYS "Wimp_UpdateWindow",,b% TO more%
PROCpaint(more%,ok%)
ENDPROC

DEF PROCredraw
LOCAL more%,ok%
ok%=FNrender
b%!0=win%
SYS "Wimp_RedrawWindow",,b% TO more%
PROCpaint(more%,ok%)
ENDPROC

REM draw the visible part of the window into the sprite (before the Wimp's
REM redraw starts, so the graphics window it sets isn't disturbed)
DEF FNrender
LOCAL ox%,oy%,vx%,vy%,vw%,vh%,s0%,s1%,s2%,s3%
IF NOT buf% THEN =FALSE
gw%!0=win% : SYS "Wimp_GetWindowState",,gw%
vx%=gw%!4 : vy%=gw%!8 : vw%=gw%!12-vx% : vh%=gw%!16-vy% : visH%=vh%
IF (vw%>>spx%)>spw% OR (vh%>>spy%)>sph% THEN =FALSE
ox%=vx%-gw%!20 : oy%=gw%!16-gw%!24
SYS "OS_SpriteOp",256+60,spa%,"buf",0 TO s0%,s1%,s2%,s3%
PROCdraw(ox%-vx%,oy%-vy%)
SYS "OS_SpriteOp",s0%,s1%,s2%,s3%
=TRUE

REM b% holds the redraw block: the visible area at 4-16, scroll at 20, 24
DEF PROCpaint(more%,ok%)
LOCAL ox%,oy%
ox%=b%!4-b%!20 : oy%=b%!16-b%!24
WHILE more%
  IF ok% THEN SYS "OS_SpriteOp",256+34,spa%,"buf",b%!4,b%!8,0 ELSE PROCdraw(ox%,oy%)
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
PROCbox(x%+20,y%-16,tw%+24,34,221,221,221)
bg%=&DDDDDD00 : PROCt(fb%,0,0,0,x%+32,y%-10,t$)
ENDPROC

REM a button: raised, or pressed in (the chosen tab)
DEF PROCbutton(x%,y%,w%,h%,t$,sel%)
IF sel% THEN PROCbox(x%,y%,w%,h%,187,187,187) ELSE PROCbox(x%,y%,w%,h%,221,221,221)
PROCbevel(x%,y%,w%,h%,sel%)
IF sel% THEN bg%=&BBBBBB00 ELSE bg%=&DDDDDD00
PROCt(fb%,0,0,0,x%+(w%-FNwidth(fb%,t$)) DIV 2,y%+h% DIV 2-8,t$)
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

DEF PROCdraw(ox%,oy%)
bg%=&DDDDDD00
PROCbox(ox%,oy%-3200,1780,3200,221,221,221)
PROCbutton(ox%+24,oy%-80,220,64,"Resources",tab%=0)
PROCbutton(ox%+252,oy%-80,180,64,"Tasks",tab%=1)
PROCbutton(ox%+440,oy%-80,200,64,"Threads",tab%=2)
PROCbutton(ox%+648,oy%-80,200,64,"Memory",tab%=3)
rx%=ox%+1740
IF mwc% THEN PROCtg(ox%+1180,oy%-56,"MWC "+FNver+"   "+STR$nw%+" worker cores") ELSE PROCtg(ox%+1180,oy%-56,"MWC isn't loaded")
IF tab%=3 THEN PROCmemory(ox%,oy%) : ENDPROC
IF NOT mwc% THEN PROCtx(ox%+40,oy%-150,msg$) : conH%=400 : ENDPROC
IF tab%=0 THEN PROCresources(ox%,oy%)
IF tab%=1 THEN PROCtasks(ox%,oy%)
IF tab%=2 THEN PROCthreads(ox%,oy%)
ENDPROC

DEF FNver
IF ver%<=0 THEN ="?"
="0.0"+STR$ver%

REM the Resources tab
DEF PROCresources(ox%,oy%)
LOCAL gx%,gy%,gw%,gh%,c%,c1%,i%,k%,x%,y%,v
PROCgroup(ox%+24,oy%-120,1716,560,"CPU history, the last 60 seconds")
gx%=ox%+48 : gw%=1500 : gh%=360 : gy%=oy%-160-gh%
PROCwell(gx%,gy%,gw%,gh%)
FOR i%=1 TO 3 : PROCbox(gx%,gy%+gh%*i%/4,gw%,2,221,221,221) : NEXT
FOR i%=1 TO 5 : PROCbox(gx%+gw%*i%/6,gy%,2,gh%,231,231,231) : NEXT
FOR i%=0 TO 4 : PROCtg(gx%+gw%+16,gy%+gh%*i%/4-8,STR$(i%*25)+"%") : NEXT
PROCtg(gx%,gy%-40,"60 s") : PROCtg(gx%+gw%/2-16,gy%-40,"30") : PROCtg(gx%+gw%-12,gy%-40,"0")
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
y%=gy%-96
FOR c%=0 TO nw%
  x%=ox%+48+c%*400
  PROCbox(x%,y%-4,40,28,cr%(c%),cg%(c%),cb%(c%)) : PROCbevel(x%,y%-4,40,28,TRUE)
  IF c%=0 AND NOT c0ok% THEN PROCtx(x%+56,y%,"Core 0  (needs MWC 0.05)") ELSE PROCtx(x%+56,y%,"Core "+STR$c%+"   "+FNf1(FNload(c%))+"%")
NEXT
REM a card per core, two to a row
y%=oy%-710
FOR c%=0 TO nw%
  x%=ox%+24+(c% MOD 2)*868
  IF c%=0 THEN PROCcard0(x%,y%) ELSE PROCcard(x%,y%,c%)
  IF c% MOD 2=1 THEN y%-=300
NEXT
IF nw% MOD 2=0 THEN y%-=300
PROCsystem(ox%+24,y%-10)
PROCmemgroup(ox%+24,y%-240)
conH%=oy%-(y%-240-280)+24
ENDPROC

REM RAM as one bar, split: applications, RMA, other dynamic areas, the
REM system (kernel, HAL, the rest), free
DEF PROCmemgroup(x%,y%)
LOCAL bx%,bw%
PROCgroup(x%,y%,1716,280,"Memory")
IF totalmem<=0 THEN PROCtg(x%+28,y%-80,"The amount of RAM can't be read here") : ENDPROC
bx%=x%+28 : bw%=1660
PROCwell(bx%,y%-104,bw%,48)
PROCmseg(bx%+2,y%-102,bw%-4,appmem,0)
PROCmseg(0,y%-102,bw%-4,rmamem,1)
PROCmseg(0,y%-102,bw%-4,damem,2)
PROCmseg(0,y%-102,bw%-4,sysmem,3)
PROCmkey(x%+28,y%-170,0,"Applications",appmem)
PROCmkey(x%+600,y%-170,1,"RMA",rmamem)
PROCmkey(x%+1150,y%-170,2,"Dynamic areas",damem)
PROCmkey(x%+28,y%-225,3,"System and other",sysmem)
PROCmkey(x%+600,y%-225,4,"Free",freemem)
PROCtg(x%+1150,y%-225,"Total") : PROCtx(x%+1380,y%-225,FNmb(totalmem)+"   ("+STR$INT((totalmem-freemem)*100/totalmem+0.5)+"% used)")
ENDPROC

REM one part of the memory bar: from where the last stopped (x%=0), w% for all of RAM
DEF PROCmseg(x%,y%,w%,b,k%)
LOCAL n%
IF x%>0 THEN mx%=x%
n%=INT(w%*b/totalmem+0.5)
IF n%>0 THEN PROCbox(mx%,y%,n%,44,FNmr(k%),FNmg(k%),FNmbl(k%)) : mx%+=n%
ENDPROC

DEF PROCmkey(x%,y%,k%,t$,b)
PROCbox(x%,y%-4,40,28,FNmr(k%),FNmg(k%),FNmbl(k%)) : PROCbevel(x%,y%-4,40,28,TRUE)
PROCtg(x%+56,y%,t$) : PROCtx(x%+330,y%,FNmb(b))
ENDPROC

REM memory colours: applications green, RMA orange, dynamic areas blue,
REM system grey, free white
DEF FNmr(k%) =VAL(MID$("000238000153255",k%*3+1,3))
DEF FNmg(k%) =VAL(MID$("153119068153255",k%*3+1,3))
DEF FNmbl(k%) =VAL(MID$("000000153153255",k%*3+1,3))

REM the Memory tab: the bar, then every dynamic area, largest first
DEF PROCmemory(ox%,oy%)
LOCAL y%,i%,j%,h%,big
PROCmemgroup(ox%+24,oy%-120)
h%=nd%*44+60 : IF h%<visH%-440-24 THEN h%=visH%-440-24
y%=oy%-440
PROCwell(ox%+24,y%-h%,1716,h%)
PROCbox(ox%+26,y%-50,1712,48,221,221,221) : PROCbevel(ox%+26,y%-50,1712,48,FALSE)
bg%=&DDDDDD00
PROCt(fb%,0,0,0,ox%+48,y%-36,"Dynamic area") : PROCt(fb%,0,0,0,ox%+760,y%-36,"Number")
PROCt(fb%,0,0,0,ox%+920,y%-36,"Size") : PROCt(fb%,0,0,0,ox%+1440,y%-36,"Maximum")
bg%=&FFFFFF00
y%-=96
big=1 : IF nd%>0 THEN big=ds(dso%(0)) : IF big<1 THEN big=1
IF nd%>0 THEN
  FOR i%=0 TO nd%-1
    j%=dso%(i%)
    IF i% AND 1 THEN PROCbox(ox%+26,y%-14,1712,44,238,238,238) : bg%=&EEEEEE00 ELSE bg%=&FFFFFF00
    PROCcell(fm%,0,0,0,ox%+48,y%,dn$(j%),ox%+760)
    IF dno%(j%)>=0 AND dno%(j%)<100000 THEN PROCtx(ox%+760,y%,STR$dno%(j%)) ELSE PROCcell(fc%,85,85,85,ox%+760,y%,"&"+STR$~dno%(j%),ox%+920)
    PROCbar(ox%+920,y%-6,240,24,ds(j%)*100/big,FNmr(2),FNmg(2),FNmbl(2))
    PROCcell(fm%,0,0,0,ox%+1180,y%,FNmb(ds(j%)),ox%+1440)
    IF dm(j%)>=&7FFFFFFF THEN PROCtg(ox%+1440,y%,"no limit") ELSE PROCtx(ox%+1440,y%,FNmb(dm(j%)))
    y%-=44
  NEXT
ENDIF
bg%=&DDDDDD00
conH%=440+h%+24
ENDPROC

DEF FNload(c%)
IF c%=0 THEN =100-idlep
=pct1(c%)

REM the sparkline: a bar a second (as RISC3D's frame-time graph)
DEF PROCspark(x%,y%,c%)
LOCAL i%,k%,v
PROCwell(x%,y%,HN%*9+4,80)
IF hn%>0 THEN
  FOR i%=0 TO hn%-1
    v=hist(c%,(hp%-hn%+i%+HN%) MOD HN%)
    k%=INT(v*76/100+0.5) : IF k%<2 THEN k%=2
    PROCbox(x%+2+(HN%-hn%+i%)*9,y%+2,7,k%,cr%(c%),cg%(c%),cb%(c%))
  NEXT
ENDIF
ENDPROC

DEF PROCcardtop(x%,y%,c%,t$)
PROCgroup(x%,y%,844,280,t$)
PROCbox(x%+24+FNwidth(fb%,t$)+40,y%-6,20,16,cr%(c%),cg%(c%),cb%(c%))
bg%=&DDDDDD00
PROCt(fbig%,0,0,0,x%+28,y%-96,FNf1(FNload(c%))+"%")
PROCspark(x%+256,y%-124,c%)
ENDPROC

DEF PROCcard(x%,y%,c%)
LOCAL t$,k%,s$,n%,o%
o%=rx% : rx%=x%+826
PROCcardtop(x%,y%,c%,"Core "+STR$c%)
IF cfl%(c%) AND 2 THEN t$="STOPPED (a core fault)" ELSE IF cur%(c%)<>0 THEN t$=FNtaskof(cur%(c%)) ELSE t$="idle"
PROCtg(x%+28,y%-180,"Running") : PROCtx(x%+220,y%-180,t$)
s$="" : n%=0
IF nk%>0 THEN
  FOR k%=0 TO nk%-1
    IF ksh(k%,c%)>=0.5 AND n%<3 THEN IF s$<>"" THEN s$+=",  "
    IF ksh(k%,c%)>=0.5 AND n%<3 THEN s$+=LEFT$(kn$(k%),20)+" "+STR$INT(ksh(k%,c%)+0.5)+"%" : n%+=1
  NEXT
ENDIF
IF s$="" THEN s$="nothing"
PROCtg(x%+28,y%-230,"Last second") : PROCtx(x%+220,y%-230,s$)
rx%=o%
ENDPROC

REM core 0: RISC OS, the desktop and every task's own code
DEF PROCcard0(x%,y%)
LOCAL i%,j%,n%,s$,b,o%
o%=rx% : rx%=x%+826
PROCcardtop(x%,y%,0,"Core 0")
IF NOT c0ok% THEN
  PROCtg(x%+28,y%-180,"RISC OS and the desktop run here.")
  PROCtg(x%+28,y%-230,"Load MWC 0.05 to see its tasks.")
  rx%=o% : ENDPROC
ENDIF
PROCtg(x%+28,y%-180,"Desktop idle") : PROCtx(x%+220,y%-180,FNf1(idlep)+"%  (the Wimp, nothing to do)")
s$="" : n%=0
IF nx%>0 THEN
  FOR i%=0 TO nx%-1
    j%=xo%(i%)
    IF xc0(j%)>=0.5 AND n%<3 THEN IF s$<>"" THEN s$+=",  "
    IF xc0(j%)>=0.5 AND n%<3 THEN s$+=LEFT$(xn$(j%),20)+" "+STR$INT(xc0(j%)+0.5)+"%" : n%+=1
  NEXT
ENDIF
IF s$="" THEN s$="nothing busy"
PROCtg(x%+28,y%-230,"Last second") : PROCtx(x%+220,y%-230,s$)
rx%=o%
ENDPROC

DEF PROCsystem(x%,y%)
PROCgroup(x%,y%,1716,200,"MWC")
PROCtg(x%+28,y%-70,"Threads") : PROCtx(x%+260,y%-70,STR$live%+" live,  "+STR$made%+" made since MWC loaded,  "+STR$nk%+" tasks with threads")
PROCtg(x%+28,y%-115,"To core 0") : PROCtx(x%+260,y%-115,STR$INT(fwdr+0.5)+" SWIs a second, sent by threads to run on core 0")
PROCtg(x%+28,y%-160,"Futexes") : PROCtx(x%+260,y%-160,STR$INT(waitr+0.5)+" sleeps and "+STR$INT(waker+0.5)+" wakes a second;  "+STR$FNu(st%!48)+" timeouts, "+STR$FNu(st%!36)+" faults in all")
ENDPROC

REM the Tasks tab: like the Task Manager, with each task's CPU on core 0 and
REM on the worker cores
DEF PROCtasks(ox%,oy%)
LOCAL y%,i%,j%,h%
h%=nx%*44+60 : IF h%<visH%-120-24-100 THEN h%=visH%-120-24-100
PROCwell(ox%+24,oy%-120-h%,1716,h%)
PROCbox(ox%+26,oy%-170,1712,48,221,221,221) : PROCbevel(ox%+26,oy%-170,1712,48,FALSE)
y%=oy%-156
bg%=&DDDDDD00
PROCt(fb%,0,0,0,ox%+48,y%,"Task") : PROCt(fb%,0,0,0,ox%+520,y%,"Memory")
PROCt(fb%,0,0,0,ox%+680,y%,"Core 0") : PROCt(fb%,0,0,0,ox%+860,y%,"Workers")
PROCt(fb%,0,0,0,ox%+1040,y%,"Threads") : PROCt(fb%,0,0,0,ox%+1180,y%,"Core 0 time")
PROCt(fb%,0,0,0,ox%+1390,y%,"Workers") : PROCt(fb%,0,0,0,ox%+1580,y%,"Polls/s")
bg%=&FFFFFF00
y%-=56
IF nx%=0 THEN PROCtg(ox%+48,y%,"No tasks") : y%-=44
IF nx%>0 THEN
FOR i%=0 TO nx%-1
  j%=xo%(i%)
  IF i% AND 1 THEN PROCbox(ox%+26,y%-14,1712,44,238,238,238) : bg%=&EEEEEE00 ELSE bg%=&FFFFFF00
  PROCcell(fm%,0,0,0,ox%+48,y%,xn$(j%),ox%+520)
  IF xm(j%)>0 THEN PROCcell(fm%,0,0,0,ox%+520,y%,FNmb(xm(j%)),ox%+680)
  IF xc0(j%)>=0 THEN PROCbar(ox%+680,y%-6,80,24,xc0(j%),cr%(0),cg%(0),cb%(0)) : PROCtx(ox%+768,y%,STR$INT(xc0(j%)+0.5)+"%")
  IF xth%(j%)>0 THEN PROCbar(ox%+860,y%-6,80,24,xw(j%)/nw%,cr%(1),cg%(1),cb%(1)) : PROCtx(ox%+948,y%,STR$INT(xw(j%)+0.5)+"%")
  IF xth%(j%)>0 THEN PROCtx(ox%+1060,y%,STR$xth%(j%))
  IF xt0(j%)>=0 THEN PROCtx(ox%+1180,y%,FNtime(xt0(j%)))
  IF xth%(j%)>0 THEN PROCtx(ox%+1390,y%,FNtime(xtw(j%)))
  IF xpr(j%)>=0 THEN PROCtx(ox%+1580,y%,STR$INT(xpr(j%)+0.5))
  y%-=44
NEXT
ENDIF
bg%=&DDDDDD00
y%=oy%-150-h%
IF NOT c0ok% THEN PROCtg(ox%+24,y%,"Core 0's columns need MWC 0.05 (interface level 4).") : y%-=40
PROCtg(ox%+24,y%,"Core 0: from a task's return from Wimp_Poll to its next Wimp_Poll (interrupts meanwhile count to it).")
PROCtg(ox%+24,y%-40,"Workers: 100% is one core. Memory: the task's application slot. Busiest first.")
conH%=oy%-(y%-40)+40
ENDPROC

DEF PROCthreads(ox%,oy%)
LOCAL y%,k%,i%,j%,n%,tg%,found%,h%
h%=FNthrows*44+80 : IF h%<visH%-120-24 THEN h%=visH%-120-24
PROCwell(ox%+24,oy%-120-h%,1716,h%)
PROCbox(ox%+26,oy%-170,1712,48,221,221,221) : PROCbevel(ox%+26,oy%-170,1712,48,FALSE)
y%=oy%-156
bg%=&DDDDDD00
PROCt(fb%,0,0,0,ox%+48,y%,"Name") : PROCt(fb%,0,0,0,ox%+700,y%,"Handle")
PROCt(fb%,0,0,0,ox%+880,y%,"Core") : PROCt(fb%,0,0,0,ox%+990,y%,"State")
PROCt(fb%,0,0,0,ox%+1200,y%,"CPU") : PROCt(fb%,0,0,0,ox%+1330,y%,"Time")
PROCt(fb%,0,0,0,ox%+1470,y%,"Moves") : PROCt(fb%,0,0,0,ox%+1600,y%,"By core")
bg%=&FFFFFF00
y%-=56 : rows%=0
IF nk%=0 THEN PROCtg(ox%+48,y%,"No threads on the worker cores") : bg%=&DDDDDD00 : conH%=h%+120+24 : ENDPROC
FOR k%=0 TO nk%-1
  PROCrowbg(ox%,y%)
  PROCtri(ox%+40,y%+10)
  PROCcell(fb%,0,0,0,ox%+72,y%,kn$(k%),ox%+880)
  PROCtg(ox%+880,y%,"0") : PROCtg(ox%+990,y%,STR$klive%(k%)+" threads")
  PROCtx(ox%+1200,y%,STR$INT(kcpu(k%)+0.5)+"%") : PROCtx(ox%+1330,y%,FNtime(ktot(k%)))
  y%-=44
  n%=0
  FOR i%=0 TO nt%-1
    IF tid%(i%)=kid%(k%) AND FNtop(i%) THEN
      found%=FALSE : IF n%>0 THEN FOR j%=0 TO n%-1 : IF tagl%(j%)=ttag%(i%) THEN found%=TRUE
      IF n%>0 THEN NEXT
      IF NOT found% AND n%<16 THEN tagl%(n%)=ttag%(i%) : n%+=1
    ENDIF
  NEXT
  IF n%>0 THEN
    FOR j%=0 TO n%-1
      tg%=tagl%(j%)
      PROCrowbg(ox%,y%)
      PROCtri(ox%+80,y%+10)
      IF tg%<>0 THEN PROCt(fm%,0,68,153,ox%+112,y%,"core-0 thread &"+STR$~tg%) ELSE PROCt(fm%,0,68,153,ox%+112,y%,"core 0 (no parent given)")
      PROCtg(ox%+880,y%,"0") : PROCtg(ox%+990,y%,"on core 0")
      y%-=44
      FOR i%=0 TO nt%-1
        IF tid%(i%)=kid%(k%) AND ttag%(i%)=tg% THEN IF FNtop(i%) THEN PROCthrow(ox%,y%,i%,2)
      NEXT
    NEXT
  ENDIF
  y%-=12
NEXT
bg%=&DDDDDD00
conH%=h%+120+24
ENDPROC

REM the Threads tab's rows: each task, its core-0 parents, its threads
DEF FNthrows
LOCAL k%,i%,j%,n%,found%,r%
r%=nk%+nt%
IF nk%=0 OR nt%=0 THEN =r%
FOR k%=0 TO nk%-1
  n%=0
  FOR i%=0 TO nt%-1
    IF tid%(i%)=kid%(k%) AND FNtop(i%) THEN
      found%=FALSE : IF n%>0 THEN FOR j%=0 TO n%-1 : IF tagl%(j%)=ttag%(i%) THEN found%=TRUE
      IF n%>0 THEN NEXT
      IF NOT found% AND n%<16 THEN tagl%(n%)=ttag%(i%) : n%+=1
    ENDIF
  NEXT
  r%+=n%
NEXT
=r%

REM a thread's row, then the threads it made (nested)
DEF PROCthrow(ox%,RETURN y%,i%,d%)
LOCAL j%,x%
PROCrowbg(ox%,y%)
x%=ox%+56+d%*40
PROCbox(x%-24,y%+8,16,2,153,153,153)
PROCbox(x%-24,y%+8,2,30,153,153,153)
PROCcell(fm%,0,0,0,x%,y%,FNthr(i%),ox%+700)
PROCt(fc%,85,85,85,ox%+700,y%,"&"+STR$~th%(i%))
IF tco%(i%)>=1 AND tco%(i%)<=4 THEN PROCbox(ox%+880,y%-4,20,24,cr%(tco%(i%)),cg%(tco%(i%)),cb%(tco%(i%)))
IF tco%(i%)>=1 THEN PROCtx(ox%+910,y%,STR$tco%(i%)) ELSE PROCtg(ox%+880,y%,"-")
IF tst%(i%)=5 THEN PROCt(fm%,221,0,0,ox%+990,y%,FNstate(tst%(i%))) ELSE PROCtx(ox%+990,y%,FNstate(tst%(i%)))
PROCtx(ox%+1200,y%,STR$INT(tcpu(i%)+0.5)+"%")
PROCtx(ox%+1330,y%,FNtime(tt(i%)/fr))
PROCtx(ox%+1470,y%,STR$tmv%(i%))
PROCcoresplit(ox%+1600,y%-2,i%)
y%-=44
IF d%<6 THEN
  FOR j%=0 TO nt%-1
    IF tpar%(j%)=th%(i%) THEN PROCthrow(ox%,y%,j%,d%+1)
  NEXT
ENDIF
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
PROCwell(x%,y%,120,20)
IF t<=0 THEN ENDPROC
x2%=x%
FOR c%=1 TO nw%
  w%=INT(120*tct(i%,c%)/t+0.5)
  IF w%>0 THEN PROCbox(x2%,y%,w%,20,cr%(c%),cg%(c%),cb%(c%)) : x2%+=w%
NEXT
ENDPROC

DEF PROCrowbg(ox%,y%)
rows%+=1
IF rows% AND 1 THEN PROCbox(ox%+26,y%-14,1712,44,238,238,238) : bg%=&EEEEEE00 ELSE bg%=&FFFFFF00
ENDPROC

DEF PROCtri(x%,y%)
PROCcol(85,85,85)
MOVE x%,y%+10 : MOVE x%+20,y%+10 : PLOT 85,x%+10,y%-4
ENDPROC

DEF PROCerror
LOCAL e%
e%=b%+512 : !e%=ERR : $(e%+4)=REPORT$+" (line "+STR$ERL+")"
SYS "Wimp_ReportError",e%,2,"Cores"
SYS "Wimp_CloseDown"
END
ENDPROC
