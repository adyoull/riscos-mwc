REM !Cores 0.2: a system monitor for multicore RISC OS with MWC, after the
REM Linux System Monitor (CPU history, a process tree) and RISC3D's stats
REM panel. Resources: a 60 s CPU history with one line per worker core, then
REM a card per core (load, the thread on it, which tasks used it in the last
REM second). Threads: each task, its core-0 threads (as the client tagged
REM them), and the threads they made, nested.
REM Needs MWC 0.04 (interface level 3); MWC 0.03 shows without parents.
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
cr%(0)=150 : cg%(0)=150 : cb%(0)=160
cr%(1)=237 : cg%(1)=91 : cb%(1)=59
cr%(2)=53 : cg%(2)=132 : cb%(2)=228
cr%(3)=51 : cg%(3)=209 : cb%(3)=122
cr%(4)=192 : cg%(4)=97 : cb%(4)=203
SYS "Wimp_Initialise",310,&4B534154,"Cores",0 TO ,task%
SYS "Font_FindFont",,"Homerton.Bold",12*16,12*16,0,0 TO fb%
SYS "Font_FindFont",,"Homerton.Medium",10*16,10*16,0,0 TO fm%
SYS "Font_FindFont",,"Corpus.Medium",10*16,10*16,0,0 TO fc%
SYS "Font_FindFont",,"Homerton.Bold",20*16,20*16,0,0 TO fbig%
mwc%=FALSE : lvl%=0 : nw%=0 : nt%=0 : nk%=0 : pn%=0 : prevnow=0 : msg$="" : fwdr=0 : waitr=0 : waker=0 : live%=0 : made%=0 : prevfwd=0 : prevwait=0 : prevwake=0 : hp%=0 : hn%=0 : ver%=0 : fr=1
tab%=0 : rows%=0
PROCbufinit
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
IF open% THEN PROCsample : PROCupdate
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
$ttl%="Cores: MWC system monitor"
b%!0=160 : b%!4=180 : b%!8=160+1780 : b%!12=180+1880 : b%!16=0 : b%!20=0 : b%!24=-1
b%!28=&FF000002
b%?32=7 : b%?33=2 : b%?34=7 : b%?35=7 : b%?36=3 : b%?37=1 : b%?38=12 : b%?39=0
b%!40=0 : b%!44=-3200 : b%!48=1780 : b%!52=0
b%!56=&119 : b%!60=&3000 : b%!64=1 : b%!68=0
b%!72=ttl% : b%!76=-1 : b%!80=64 : b%!84=0
SYS "Wimp_CreateWindow",,b% TO win%
ENDPROC

DEF PROCmenu
$mb%="Cores" : mb%?12=7 : mb%?13=2 : mb%?14=7 : mb%?15=0
mb%!16=160 : mb%!20=44 : mb%!24=0
mb%!28=&80 : mb%!32=-1 : mb%!36=&07000021 : $(mb%+40)="Quit"
ENDPROC

DEF PROCclick
LOCAL x%,y%
IF b%!12=-2 THEN
  IF b%!8=2 THEN SYS "Wimp_CreateMenu",,mb%,b%!0-64,96+44 ELSE PROCopen
  ENDPROC
ENDIF
IF b%!12<>win% THEN ENDPROC
x%=b%!0 : y%=b%!4
b%!0=win% : SYS "Wimp_GetWindowState",,b%
x%-=b%!4-b%!20 : y%-=b%!16-b%!24
IF y%>-72 AND y%<0 THEN
  IF x%<300 THEN tab%=0 ELSE IF x%<560 THEN tab%=1
  SYS "Wimp_ForceRedraw",win%,0,-3200,1780,0
ENDIF
ENDPROC

DEF PROCopen
b%!0=win% : SYS "Wimp_GetWindowState",,b%
b%!28=-1 : SYS "Wimp_OpenWindow",,b%
open%=TRUE : PROCsample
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
IF wi%=0 THEN ="task &"+STR$~id%
SYS "XTaskManager_TaskNameFromHandle",wi% TO p% ;f%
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
vx%=gw%!4 : vy%=gw%!8 : vw%=gw%!12-vx% : vh%=gw%!16-vy%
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

REM text in an outline font: f% handle, colour, over background bg%
DEF PROCt(f%,r%,g%,b2%,x%,y%,t$)
SYS "ColourTrans_SetFontColours",f%,bg%,(b2%<<24)+(g%<<16)+(r%<<8),14
SYS "Font_Paint",f%,t$,&10,x%,y%
ENDPROC

DEF PROCbox(x%,y%,w%,h%,r%,g%,b2%)
PROCcol(r%,g%,b2%) : RECTANGLE FILL x%,y%,w%,h%
ENDPROC

DEF PROCdraw(ox%,oy%)
bg%=&1C181800
PROCbox(ox%,oy%-3200,1780,3200,24,24,28)
REM tabs
PROCbox(ox%,oy%-72,1780,72,34,34,40)
IF tab%=0 THEN PROCbox(ox%+16,oy%-72,260,6,120,200,255) ELSE PROCbox(ox%+296,oy%-72,240,6,120,200,255)
bg%=&28222200
IF tab%=0 THEN PROCt(fb%,255,255,255,ox%+40,oy%-46,"Resources") ELSE PROCt(fb%,150,150,160,ox%+40,oy%-46,"Resources")
IF tab%=1 THEN PROCt(fb%,255,255,255,ox%+320,oy%-46,"Threads") ELSE PROCt(fb%,150,150,160,ox%+320,oy%-46,"Threads")
PROCt(fm%,120,200,255,ox%+1180,oy%-46,"MWC "+FNver+"  "+STR$nw%+" worker cores")
bg%=&1C181800
IF NOT mwc% THEN PROCt(fb%,230,80,70,ox%+40,oy%-140,msg$) : ENDPROC
IF tab%=0 THEN PROCresources(ox%,oy%) ELSE PROCthreads(ox%,oy%)
ENDPROC

DEF FNver
IF ver%<=0 THEN ="?"
="0.0"+STR$ver%

REM the Resources tab: CPU history (as Linux's System Monitor), then a card
REM per core (as RISC3D's stats panel)
DEF PROCresources(ox%,oy%)
LOCAL gx%,gy%,gw%,gh%,c%,i%,k%,x%,y%,v,t$,n%,s$
PROCt(fb%,255,255,255,ox%+40,oy%-130,"CPU History")
PROCt(fm%,150,150,160,ox%+330,oy%-130,"worker cores, last 60 seconds")
gx%=ox%+40 : gw%=1500 : gh%=380 : gy%=oy%-180-gh%
PROCbox(gx%,gy%,gw%,gh%,18,18,22)
FOR i%=0 TO 4
  y%=gy%+gh%*i%/4 : PROCbox(gx%,y%,gw%,2,52,52,60)
  PROCt(fm%,150,150,160,gx%+gw%+16,y%-8,STR$(i%*25)+"%")
NEXT
FOR i%=0 TO 6 : PROCbox(gx%+gw%*i%/6,gy%,2,gh%,44,44,52) : NEXT
PROCt(fm%,150,150,160,gx%,gy%-40,"60 seconds")
PROCt(fm%,150,150,160,gx%+gw%/2-40,gy%-40,"30")
PROCt(fm%,150,150,160,gx%+gw%-16,gy%-40,"0")
IF hn%>1 THEN
  FOR c%=1 TO nw%
    PROCcol(cr%(c%),cg%(c%),cb%(c%))
    FOR k%=0 TO 2 STEP 2
      FOR i%=0 TO hn%-1
        v=hist(c%,(hp%-hn%+i%+HN%) MOD HN%)
        x%=gx%+gw%-(hn%-1-i%)*gw%/(HN%-1) : y%=gy%+k%+v*(gh%-4)/100
        IF i%=0 THEN MOVE x%,y% ELSE DRAW x%,y%
      NEXT
    NEXT
  NEXT
ENDIF
REM legend
y%=gy%-100
FOR c%=0 TO nw%
  IF c%=0 THEN x%=ox%+40 ELSE x%=ox%+520+(c%-1)*380
  PROCbox(x%,y%-6,36,28,cr%(c%),cg%(c%),cb%(c%))
  IF c%=0 THEN PROCt(fm%,200,200,210,x%+52,y%,"Core 0  not measured") ELSE PROCt(fm%,200,200,210,x%+52,y%,"Core "+STR$c%+"   "+FNf1(pct1(c%))+"%")
NEXT
REM a card per worker core
y%=y%-70
FOR c%=1 TO nw%
  PROCcard(ox%+40,y%,c%)
  y%-=232
NEXT
PROCsystem(ox%+40,y%)
ENDPROC

DEF PROCcard(x%,y%,c%)
LOCAL h%,t$,k%,s$,i%,v,bx%,n%
h%=216
PROCbox(x%,y%-h%,1660,h%,12,12,16)
PROCbox(x%,y%-4,1660,4,cr%(c%),cg%(c%),cb%(c%))
bg%=&100C0C00
PROCt(fb%,cr%(c%),cg%(c%),cb%(c%),x%+24,y%-52,"Core "+STR$c%)
PROCt(fbig%,255,255,255,x%+220,y%-58,FNf1(pct1(c%))+"%")
IF cfl%(c%) AND 2 THEN t$="STOPPED (a core fault)" ELSE IF cur%(c%)<>0 THEN t$=FNtaskof(cur%(c%)) ELSE t$="idle"
PROCt(fm%,170,170,170,x%+24,y%-110,"Running")
PROCt(fm%,255,255,255,x%+200,y%-110,LEFT$(t$,60))
s$="" : n%=0
IF nk%>0 THEN
FOR k%=0 TO nk%-1
  IF ksh(k%,c%)>=0.5 AND n%<3 THEN IF s$<>"" THEN s$+="   "
  IF ksh(k%,c%)>=0.5 AND n%<3 THEN s$+=LEFT$(kn$(k%),24)+" "+STR$INT(ksh(k%,c%)+0.5)+"%" : n%+=1
NEXT
ENDIF
IF s$="" THEN s$="nothing"
PROCt(fm%,170,170,170,x%+24,y%-160,"Last second")
PROCt(fm%,255,255,255,x%+200,y%-160,LEFT$(s$,70))
REM the sparkline: a bar a second, as RISC3D's frame-time graph
bx%=x%+1660-24-HN%*10
PROCbox(bx%,y%-h%+24,HN%*10,140,26,26,32)
PROCbox(bx%,y%-h%+24+70,HN%*10,2,70,70,80)
IF hn%>0 THEN FOR i%=0 TO hn%-1
  IF hn%>0 THEN v=hist(c%,(hp%-hn%+i%+HN%) MOD HN%)
  k%=INT(v*140/100+0.5) : IF k%<2 THEN k%=2
  IF hn%>0 THEN PROCbox(bx%+(HN%-hn%+i%)*10,y%-h%+24,8,k%,cr%(c%),cg%(c%),cb%(c%))
IF hn%>0 THEN NEXT
bg%=&1C181800
ENDPROC

DEF PROCsystem(x%,y%)
LOCAL h%
h%=200
PROCbox(x%,y%-h%,1660,h%,12,12,16)
PROCbox(x%,y%-4,1660,4,120,200,255)
bg%=&100C0C00
PROCt(fb%,120,200,255,x%+24,y%-52,"MWC")
PROCt(fm%,170,170,170,x%+24,y%-100,"Threads")
PROCt(fm%,255,255,255,x%+240,y%-100,STR$live%+" live   "+STR$made%+" made since MWC loaded   "+STR$nk%+" tasks")
PROCt(fm%,170,170,170,x%+24,y%-140,"Core 0")
PROCt(fm%,255,255,255,x%+240,y%-140,STR$INT(fwdr+0.5)+" SWIs a second sent to it by threads")
PROCt(fm%,170,170,170,x%+24,y%-180,"Futex")
PROCt(fm%,255,255,255,x%+240,y%-180,STR$INT(waitr+0.5)+" sleeps   "+STR$INT(waker+0.5)+" wakes a second   ("+STR$FNu(st%!48)+" timeouts, "+STR$FNu(st%!36)+" faults in all)")
bg%=&1C181800
ENDPROC

REM the Threads tab: a tree. Each task (its core-0 side), then each core-0
REM thread that made threads (the parent tag the client gave), then the aux
REM threads, with children nested under the aux thread that made them.
DEF PROCthreads(ox%,oy%)
LOCAL y%,k%,i%,j%,n%,tg%,found%
y%=oy%-120
PROCbox(ox%,y%-12,1780,48,34,34,40)
bg%=&28222200
PROCt(fm%,200,200,210,ox%+40,y%,"Name")
PROCt(fm%,200,200,210,ox%+700,y%,"Handle")
PROCt(fm%,200,200,210,ox%+880,y%,"Core")
PROCt(fm%,200,200,210,ox%+990,y%,"State")
PROCt(fm%,200,200,210,ox%+1200,y%,"CPU")
PROCt(fm%,200,200,210,ox%+1330,y%,"Time")
PROCt(fm%,200,200,210,ox%+1480,y%,"Moves")
PROCt(fm%,200,200,210,ox%+1610,y%,"By core")
bg%=&1C181800
y%-=56 : rows%=0
IF nk%=0 THEN PROCt(fm%,150,150,160,ox%+40,y%,"No threads on the worker cores") : ENDPROC
FOR k%=0 TO nk%-1
  PROCrowbg(ox%,y%)
  PROCtri(ox%+24,y%+10)
  PROCt(fb%,255,255,255,ox%+56,y%,LEFT$(kn$(k%),40))
  PROCt(fm%,150,150,160,ox%+880,y%,"0")
  PROCt(fm%,150,150,160,ox%+990,y%,STR$klive%(k%)+" threads")
  PROCt(fm%,255,255,255,ox%+1200,y%,STR$INT(kcpu(k%)+0.5)+"%")
  PROCt(fm%,255,255,255,ox%+1330,y%,FNtime(ktot(k%)))
  y%-=44
  REM the core-0 parents: distinct tags of this task's threads made on core 0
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
      PROCtri(ox%+64,y%+10)
      IF tg%<>0 THEN PROCt(fm%,120,200,255,ox%+96,y%,"core-0 thread &"+STR$~tg%) ELSE PROCt(fm%,120,200,255,ox%+96,y%,"core 0 (no parent given)")
      PROCt(fm%,150,150,160,ox%+880,y%,"0")
      PROCt(fm%,150,150,160,ox%+990,y%,"on core 0")
      y%-=44
      FOR i%=0 TO nt%-1
        IF tid%(i%)=kid%(k%) AND ttag%(i%)=tg% THEN IF FNtop(i%) THEN PROCthrow(ox%,y%,i%,2)
      NEXT
    NEXT
  ENDIF
  y%-=12
NEXT
ENDPROC

REM a thread's row, then the threads it made (nested)
DEF PROCthrow(ox%,RETURN y%,i%,d%)
LOCAL j%,c%,s$,x%
PROCrowbg(ox%,y%)
x%=ox%+40+d%*40
PROCbox(x%-24,y%+8,16,2,90,90,100)
PROCbox(x%-24,y%+8,2,30,90,90,100)
PROCt(fm%,255,255,255,x%,y%,LEFT$(FNthr(i%),28-d%*2))
PROCt(fc%,170,170,170,ox%+700,y%,"&"+STR$~th%(i%))
IF tco%(i%)>=1 AND tco%(i%)<=4 THEN PROCbox(ox%+880,y%-4,20,24,cr%(tco%(i%)),cg%(tco%(i%)),cb%(tco%(i%)))
IF tco%(i%)>=1 THEN PROCt(fm%,255,255,255,ox%+910,y%,STR$tco%(i%)) ELSE PROCt(fm%,150,150,160,ox%+880,y%,"-")
IF tst%(i%)=5 THEN PROCt(fm%,230,80,70,ox%+990,y%,FNstate(tst%(i%))) ELSE PROCt(fm%,200,200,210,ox%+990,y%,FNstate(tst%(i%)))
PROCt(fm%,255,255,255,ox%+1200,y%,STR$INT(tcpu(i%)+0.5)+"%")
PROCt(fm%,255,255,255,ox%+1330,y%,FNtime(tt(i%)/fr))
PROCt(fm%,200,200,210,ox%+1480,y%,STR$tmv%(i%))
REM time on each core, as a bar split in the cores' colours
PROCcoresplit(ox%+1610,y%-2,i%)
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

DEF PROCcoresplit(x%,y%,i%)
LOCAL c%,t,w%,x2%
t=0 : FOR c%=1 TO nw% : t+=tct(i%,c%) : NEXT
PROCbox(x%,y%,140,20,40,40,48)
IF t<=0 THEN ENDPROC
x2%=x%
FOR c%=1 TO nw%
  w%=INT(140*tct(i%,c%)/t+0.5)
  IF w%>0 THEN PROCbox(x2%,y%,w%,20,cr%(c%),cg%(c%),cb%(c%)) : x2%+=w%
NEXT
ENDPROC

DEF PROCrowbg(ox%,y%)
rows%+=1
IF rows% AND 1 THEN PROCbox(ox%,y%-14,1780,44,30,30,36)
ENDPROC

DEF PROCtri(x%,y%)
PROCcol(170,170,180)
MOVE x%,y%+10 : MOVE x%+20,y%+10 : PLOT 85,x%+10,y%-4
ENDPROC

DEF PROCerror
LOCAL e%
e%=b%+512 : !e%=ERR : $(e%+4)=REPORT$+" (line "+STR$ERL+")"
SYS "Wimp_ReportError",e%,2,"Cores"
SYS "Wimp_CloseDown"
END
ENDPROC
