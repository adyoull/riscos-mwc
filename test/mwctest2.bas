REM MWC 0.01 tests of the cases test 1 didn't cover. MWCTest2 <mode>:
REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
REM  slot   - writers run while the slot grows by 2 MB and shrinks back; a new
REM           thread reads the grown memory
REM  pages  - writers run while a dynamic area claims their physical pages
REM           (and the page at &8000), so the OS moves them
REM  quit   - a Wimp task ends with threads still running
REM  newapp - a plain program ends with threads running (no Wimp task)
REM  check  - just ends (the next application, after newapp)
REM Output: SDFS::ePic.$.Test.MWC.out2<mode>, MWC$Test2Res. Multicore, 2026-11-30.
ON ERROR PROCerr : END
d$="SDFS::ePic.$.Test.MWC."
fh%=0 : task%=0
SYS "OS_GetEnv" TO cmd$
WHILE RIGHT$(cmd$,1)=" " : cmd$=LEFT$(cmd$,LEN cmd$-1) : ENDWHILE
p%=LEN cmd$ : WHILE p%>0 AND MID$(cmd$,p%,1)<>" " : p%-=1 : ENDWHILE : m$=MID$(cmd$,p%+1)
IF m$="check" THEN PRINT "check: a new application" : END
SYS "XOS_Module",18,"MWC" TO ;f%
IF f% AND 1 THEN SYS "OS_Module",1,d$+"MWC"
DIM buf% 256, jb% 2048, code% 512, blk% 12
SYS "OS_File",16,d$+"mjob",jb%,0
SYS "OS_SynchroniseCodeAreas",1,jb%,jb%+2047
entry%=jb%+!jb%
DIM sh% 320 : FOR i%=0 TO 316 STEP 4 : sh%!i%=0 : NEXT
nw%=3 : words%=16384
DIM ag%(nw%+1), h%(nw%+1), bf%(nw%+1)
FOR t%=0 TO nw%+1
  DIM a% 32 : FOR i%=0 TO 28 STEP 4 : a%!i%=0 : NEXT : a%!0=sh% : a%!4=96 : ag%(t%)=a%
  DIM k% 16400 : sk%=(k%+16384) AND NOT 7 : a%!28=sk%
NEXT
FOR t%=0 TO nw%-1 : DIM b% words%*4+4096 : b%=(b%+4095) AND NOT 4095 : bf%(t%)=b% : ag%(t%)!8=b% : ag%(t%)!12=words% : NEXT
IF m$<>"newapp" AND m$<>"rechain" AND m$<>"notmine" THEN SYS "Wimp_Initialise",310,&4B534154,"MWC test 2",0 TO ,task%
fh%=OPENOUT(d$+"out2"+m$)
ok%=TRUE
CASE m$ OF
WHEN "slot" : PROCslot
WHEN "plain" : PROCplain
WHEN "nopoll" : PROCnopoll
WHEN "pages" : PROCpages
WHEN "pages0" : PROCpages
WHEN "pagesx" : PROCpages
WHEN "quit" : PROCquit
WHEN "timed" : PROCtimed
WHEN "tprw" : PROCtprw
WHEN "guard" : PROCguard
WHEN "callaswi" : PROCcallaswi
WHEN "cost" : PROCcost
WHEN "rechain" : PROCrechain
WHEN "notmine" : PROCnotmine
WHEN "newapp" : PROCnewapp
WHEN "load" : PROCload
WHEN "family" : PROCfamily
OTHERWISE : PROCp("unknown mode "+m$) : ok%=FALSE
ENDCASE
PROCp(FNok(ok%)+": "+m$)
SYS "OS_SetVarVal","MWC$Test2Res",last$,LEN last$,0,4
CLOSE#fh% : fh%=0
IF task% THEN SYS "Wimp_CloseDown",task%,&4B534154
END

DEF PROCstart(n%)
LOCAL t%,i%
FOR t%=0 TO nw%-1 : FOR i%=0 TO words%-1 : bf%(t%)!(i%*4)=0 : NEXT : ag%(t%)!16=0 : NEXT
FOR t%=0 TO n%-1 : SYS "MWC_ThreadCreate",entry%,ag%(t%),ag%(t%)!28,0,t% TO h%(t%) : NEXT
ENDPROC

DEF PROCwait(cs%)
LOCAL t0%
t0%=TIME : REPEAT : IF task% THEN SYS "Wimp_Poll",0,buf%
UNTIL TIME-t0%>cs%
ENDPROC

REM stop the writers, wait for them, check every word of their buffers
DEF PROCstopcheck
LOCAL t%,st%,t0%,i%,bad%,p%
sh%!292=1
t0%=TIME : REPEAT : PROCwait(2) : st%=0 : FOR t%=0 TO nw%-1 : SYS "MWC_ThreadInfo",h%(t%) TO s% : IF s%>=3 THEN st%+=1
NEXT : UNTIL st%=nw% OR TIME-t0%>500
FOR t%=0 TO nw%-1
  SYS "MWC_ThreadInfo",h%(t%) TO s%,res%,fk%,fsr%,far%,fpc%,sl%,mg%
  p%=ag%(t%)!16 : bad%=0 : lo%=&7FFFFFFF : hi%=-&7FFFFFFF : fi%=-1 : li%=-1
  FOR i%=0 TO words%-1 : d%=p%-bf%(t%)!(i%*4) : IF d%<>0 THEN bad%+=1 : IF fi%<0 THEN fi%=i%
  IF d%<>0 THEN li%=i%
  IF d%<lo% THEN lo%=d%
  IF d%>hi% THEN hi%=d%
  NEXT
  PROCp("writer "+STR$t%+": state "+STR$s%+" result "+STR$res%+" passes "+STR$p%+", words wrong "+STR$bad%+" (passes-word "+STR$lo%+".."+STR$hi%+", words "+STR$fi%+".."+STR$li%+"), slices "+STR$sl%+", moves "+STR$mg%+FNfault)
  IF s%<>3 OR res%<>96 OR bad%<>0 OR p%<2 THEN ok%=FALSE
  SYS "XMWC_ThreadFree",h%(t%)
NEXT
ENDPROC

DEF FNfault
IF fk%=0 THEN =""
=", FAULT "+STR$fk%+" at &"+STR$~fpc%+" FSR &"+STR$~fsr%+" FAR &"+STR$~far%

DEF PROCplain
sh%!292=0 : PROCstart(nw%)
PROCwait(60)
PROCstopcheck
ENDPROC

REM load: two writers for 8 s, then a third for 8 s (to watch in !Cores)
DEF PROCload
sh%!292=0 : PROCstart(2)
PROCwait(800)
SYS "MWC_ThreadCreate",entry%,ag%(2),ag%(2)!28,0,2 TO h%(2)
PROCwait(800)
PROCstopcheck
ENDPROC

REM family (MWC 0.04, level 3): named threads with parent tags; a spawner
REM thread makes a named child through core 0 and renames itself
DEF PROCfamily
LOCAL sp%,nm%,rt%,hs%,hc%,i%,t0%,s%,ok2%,j%
DIM sp% 32, nm% 128, rt% 160
FOR t%=0 TO 2 : FOR i%=0 TO words%-1 : bf%(t%)!(i%*4)=0 : NEXT : NEXT
$nm%="writer 0" : $(nm%+32)="spawner" : $(nm%+64)="spawner child" : $(nm%+96)="spawner renamed"
sh%!292=0
a%=ag%(0) : a%!4=96 : a%!8=bf%(0) : a%!12=words% : a%!16=0
SYS "MWC_ThreadCreate",entry%,a%,a%!28,3,0,&C0DE0001,nm% TO h%(0)
a%=ag%(1) : a%!4=96 : a%!8=bf%(1) : a%!12=words% : a%!16=0
sp%!0=entry% : sp%!4=ag%(1) : sp%!8=ag%(1)!28 : sp%!12=nm%+64 : sp%!16=&5EA00001 : sp%!20=nm%+96
a%=ag%(3) : a%!4=94 : a%!8=sp% : a%!12=-1 : a%!16=0 : a%!20=0
SYS "MWC_ThreadCreate",entry%,a%,a%!28,3,0,&C0DE0001,nm%+32 TO hs%
t0%=TIME : REPEAT : PROCwait(5) : UNTIL ag%(3)!20<>0 OR TIME-t0%>300
hc%=ag%(3)!20 : h%(1)=hc%
PROCwait(300)
PROCp("writer 0 &"+STR$~h%(0)+": "+FNrt(h%(0)))
PROCp("spawner &"+STR$~hs%+": "+FNrt(hs%)+"; its rename gave "+STR$ag%(3)!12)
IF rt%!20<>0 OR rt%!24<>&C0DE0001 OR FNz(rt%+64)<>"spawner renamed" OR ag%(3)!12<>0 THEN ok%=FALSE : PROCp("spawner: wrong parent, tag or name")
PROCp("child &"+STR$~hc%+": "+FNrt(hc%))
IF hc%=0 OR rt%!20<>hs% OR rt%!24<>&5EA00001 OR FNz(rt%+64)<>"spawner child" THEN ok%=FALSE : PROCp("child: wrong parent, tag or name")
SYS "MWC_ReadThread",h%(0),rt%,160
IF rt%!20<>0 OR rt%!24<>&C0DE0001 OR FNz(rt%+64)<>"writer 0" THEN ok%=FALSE : PROCp("writer 0: wrong parent, tag or name")
PROCwait(500)
sh%!292=1
t0%=TIME : REPEAT : PROCwait(2) : SYS "MWC_ThreadInfo",h%(0) TO s% : SYS "MWC_ThreadInfo",hc% TO s2% : SYS "MWC_ThreadInfo",hs% TO s3% : UNTIL (s%>=3 AND s2%>=3 AND s3%>=3) OR TIME-t0%>500
FOR j%=0 TO 2
  IF j%=0 THEN hh%=h%(0)
  IF j%=1 THEN hh%=hs%
  IF j%=2 THEN hh%=hc%
  PROCp("ended &"+STR$~hh%+": "+FNrt(hh%))
  IF rt%!12<>3 THEN ok%=FALSE
  IF ABS(FNsum-FNu64(rt%+32))>2 THEN ok%=FALSE : PROCp("  per-core times don't add up to the total")
  SYS "XMWC_ThreadFree",hh%
NEXT
ENDPROC

DEF FNu(x%) : IF x%<0 THEN =x%+2^32
=x%
DEF FNu64(p%) =FNu(p%!0)+FNu(p%!4)*2^32
DEF FNz(p%)
LOCAL z$ : z$=""
WHILE ?p%<>0 AND LEN z$<40 : z$+=CHR$?p% : p%+=1 : ENDWHILE
=z$

DEF FNsum
LOCAL c%,t : t=0
FOR c%=0 TO nw%-1 : t+=FNu64(rt%+80+c%*8) : NEXT
=t

REM read a thread with MWC_ReadThread into rt% and describe it
DEF FNrt(hh%)
LOCAL n%,c%,o$
SYS "MWC_ReadThread",hh%,rt%,160 TO n%
o$="state "+STR$rt%!12+" core "+STR$rt%!16+" parent &"+STR$~rt%!20+" tag &"+STR$~rt%!24+" name """+FNz(rt%+64)+""" result "+STR$rt%!56+" time "+STR$(INT(FNu64(rt%+32)/1E4)/100)+" Mticks; by core"
FOR c%=0 TO nw%-1 : o$+=" "+STR$(INT(FNu64(rt%+80+c%*8)/1E4)/100) : NEXT
=o$+" (bytes "+STR$n%+")"

DEF PROCnopoll
LOCAL t0%,tk%
tk%=task% : task%=0
sh%!292=0 : PROCstart(nw%)
t0%=TIME
REPEAT
UNTIL TIME-t0%>60
PROCstopcheck
task%=tk%
ENDPROC

DEF PROCslot
LOCAL cur%,nxt%,new%,end%,i%,s%,e%,base%
sh%!292=0 : PROCstart(nw%)
PROCwait(20)
SYS "Wimp_SlotSize",-1,-1 TO cur%,nxt%
SYS "OS_GetEnv" TO ,end%
SYS "Wimp_SlotSize",cur%+2048*1024,-1 TO new%
SYS "OS_GetEnv" TO ,e%
PROCp("slot "+STR$(cur%>>10)+"K -> "+STR$(new%>>10)+"K; memory limit &"+STR$~end%+" -> &"+STR$~e%)
IF new%<cur%+2048*1024 THEN PROCp("couldn't grow the slot") : ok%=FALSE : ENDPROC
base%=(end%+&FFFFF) AND NOT &FFFFF : s%=0
FOR i%=0 TO 262143 : base%!(i%*4)=i%*7+1 : s%+=i%*7+1 : NEXT
a%=ag%(nw%) : a%!4=97 : a%!8=base% : a%!12=262144 : a%!20=0
SYS "MWC_ThreadCreate",entry%,a%,a%!28,0,0 TO h%(nw%)
t0%=TIME : REPEAT : PROCwait(1) : SYS "MWC_ThreadInfo",h%(nw%) TO st% : UNTIL st%>=3 OR TIME-t0%>300
SYS "MWC_ThreadInfo",h%(nw%) TO s2%,res%,fk%,fsr%,far%,fpc%
PROCp("reader of the new memory at &"+STR$~base%+": state "+STR$s2%+" result "+STR$res%+", sum &"+STR$~a%!20+" (expected &"+STR$~s%+")"+FNfault)
IF s2%<>3 OR a%!20<>s% THEN ok%=FALSE
SYS "XMWC_ThreadFree",h%(nw%)
PROCwait(20)
SYS "Wimp_SlotSize",cur%,-1 TO new%
SYS "OS_GetEnv" TO ,e%
PROCp("slot back to "+STR$(new%>>10)+"K; memory limit &"+STR$~e%)
PROCwait(20)
PROCstopcheck
ENDPROC

DEF PROCpages
LOCAL np%,i%,t%,da%,r%,pass%
FOR pass%=0 TO 2 STEP 2
P%=code%
[ OPT pass%
.hand
CMP R0,#0
BNE hret
STMFD R13!,{R1,R4-R6}
ADR R4,ptab
MOV R5,#0
.hl
CMP R5,R2
BGE hdone
LDR R6,[R4,R5,LSL #2]
STR R6,[R1,#0]
ADD R1,R1,#12
ADD R5,R5,#1
B hl
.hdone
LDMFD R13!,{R1,R4-R6}
.hret
CMP R0,R0
MOV PC,R14
.ptab
]
NEXT pass%
REM the pages: two of each writer's buffer, and the page at &8000
np%=0
FOR t%=0 TO nw%-1 : FOR i%=0 TO 1
  blk%!0=0 : blk%!4=bf%(t%)+i%*20480 : blk%!8=0 : SYS "OS_Memory",&A00,blk%,1 : ptab!(np%*4)=blk%!0 : np%+=1
NEXT : NEXT
IF m$="pages0" THEN blk%!0=0 : blk%!4=&8000 : blk%!8=0 : SYS "OS_Memory",&A00,blk%,1 : ptab!(np%*4)=blk%!0 : np%+=1
r$="pages wanted:" : FOR i%=0 TO np%-1 : r$+=" "+STR$ptab!(i%*4) : NEXT : PROCp(r$)
SYS "OS_SynchroniseCodeAreas",1,code%,code%+511
IF m$<>"pagesx" THEN sh%!292=0 : PROCstart(nw%)
PROCwait(20)
SYS "OS_DynamicArea",0,-1,0,-1,&180,1024*1024,hand,0,"MWC test pages" TO ,da%
SYS "OS_ChangeDynamicArea",da%,np%*4096 TO ,r%
PROCp("dynamic area "+STR$da%+" grown by "+STR$r%+" bytes")
blk%!0=0 : blk%!4=bf%(0) : blk%!8=0 : SYS "OS_Memory",&A00,blk%,1
PROCp("writer 0's first page is now page "+STR$blk%!0+" (it was "+STR$ptab!0+")")
PROCwait(30)
IF m$<>"pagesx" THEN PROCstopcheck
SYS "OS_DynamicArea",1,da%
ENDPROC

REM UnixLib rc7's guard page: an ARMEABISupport mmap block's PROT_NONE page,
REM read by an aux thread: a fault reported through the fault word (MWC's own
REM abort vector; ARMEABISupport's handler mustn't see it)
REM 0.02: SWIs through OS_CallASWIR12/OS_CallASWI from an aux thread (as
REM _swix does), and core-0 MWC SWIs keeping r1-r3
REM What making a thread costs: MWC_ThreadCreate, the thread's run to its
REM end (a trivial thread), and MWC_ThreadFree, each timed with the counter
DEF PROCcost
LOCAL i%,n%,fr%,lo%,c0%,c1%,c2%,c3%,tc%,tr%,tf%,mx%,st%,h%
SYS "MWC_Info" TO ,,fr%
n%=100 : tc%=0 : tr%=0 : tf%=0 : mx%=0
a%=ag%(0) : a%!4=97 : a%!8=sh% : a%!12=1
FOR i%=1 TO n%
  SYS "MWC_ReadCounter" TO c0%
  SYS "MWC_ThreadCreate",entry%,a%,a%!28,0,0 TO h%
  SYS "MWC_ReadCounter" TO c1%
  REPEAT : SYS "MWC_ThreadInfo",h% TO st% : UNTIL st%>=3 AND st%<6
  SYS "MWC_ReadCounter" TO c2%
  SYS "MWC_ThreadFree",h%
  SYS "MWC_ReadCounter" TO c3%
  tc%+=c1%-c0% : tr%+=c2%-c1% : tf%+=c3%-c2% : IF c1%-c0%>mx% THEN mx%=c1%-c0%
NEXT
fr%=fr% DIV 1000000
PROCp(STR$n%+" threads: create "+STR$(tc% DIV n% DIV fr%)+" us (worst "+STR$(mx% DIV fr%)+"), start to end "+STR$(tr% DIV n% DIV fr%)+" us, free "+STR$(tf% DIV n% DIV fr%)+" us")
IF tc% DIV n% DIV fr%>1000 THEN ok%=FALSE
ENDPROC

DEF PROCcallaswi
LOCAL o%,ch%,st%,res%,i%,w%,b%,c%,d%,n%
DIM o% 20 : FOR i%=0 TO 16 STEP 4 : o%!i%=-7 : NEXT
a%=ag%(0) : a%!4=92 : a%!8=o%
SYS "MWC_ThreadCreate",entry%,a%,a%!28,0,0 TO ch%
t0%=TIME : REPEAT : PROCwait(1) : SYS "MWC_ThreadInfo",ch% TO st% : UNTIL st%>=3 OR TIME-t0%>300
SYS "MWC_ThreadInfo",ch% TO st%,res%
SYS "OS_ReadMonotonicTime" TO n%
PROCp("aux thread: state "+STR$st%+", result "+STR$res%+"; monotonic via r12 "+STR$o%!0+", via r10 "+STR$o%!4+" (core 0 now "+STR$n%+"); FutexWait via r12 "+STR$o%!8+", via r10 "+STR$o%!12+" (1 = on the worker); Yield "+STR$(o%!16-100))
IF st%<>3 OR res%<>92 OR o%!0<=0 OR o%!0>n% OR o%!4<=0 OR o%!8<>1 OR o%!12<>1 OR o%!16<>100 THEN ok%=FALSE
SYS "MWC_ThreadFree",ch%
DIM w% 4 : !w%=0
SYS "MWC_FutexWake",w%,1,&2222,&3333 TO ,b%,c%,d%
PROCp("core 0 FutexWake kept r1-r3: "+STR$b%+" &"+STR$~c%+" &"+STR$~d%)
IF b%<>1 OR c%<>&2222 OR d%<>&3333 THEN ok%=FALSE
SYS "MWC_Resume",&1111,&2222,&3333 TO ,b%,c%,d%
PROCp("core 0 Resume kept r1-r3: &"+STR$~b%+" &"+STR$~c%+" &"+STR$~d%)
IF b%<>&2222 OR c%<>&3333 THEN ok%=FALSE
SYS "XMWC_Kill",0,&1111,&2222,&3333 TO ,b%,c%,d%
PROCp("core 0 Kill kept r1-r3: &"+STR$~b%+" &"+STR$~c%+" &"+STR$~d%)
IF b%<>&1111 OR c%<>&2222 OR d%<>&3333 THEN ok%=FALSE
ENDPROC

DEF PROCguard
LOCAL blk%,fw%,ch%,st%,res%,fk%,fsr%,far%,fpc%,p%
OSCLI "RMEnsure ARMEABISupport 0 RMLoad System:Modules.ARMEABISupport"
SYS "ARMEABISupport_AbortOp",2
SYS "ARMEABISupport_MMapOp",0,0,65536,6,2,-1,0 TO blk%
SYS "ARMEABISupport_MMapOp",3,blk%,4096,0
SYS "ARMEABISupport_MMapOp",6,blk%,4096 TO p%
PROCp("mmap block &"+STR$~blk%+", first page protection now "+STR$p%)
DIM fw% 4 : !fw%=0 : SYS "MWC_SetFaultWord",fw%
a%=ag%(0) : a%!4=93 : a%!8=blk% : a%!20=-1
SYS "MWC_ThreadCreate",entry%,a%,a%!28,0,0 TO ch%
t0%=TIME : REPEAT : PROCwait(1) : SYS "MWC_ThreadInfo",ch% TO st% : UNTIL st%>=3 OR TIME-t0%>300
SYS "MWC_ThreadInfo",ch% TO st%,res%,fk%,fsr%,far%,fpc%
PROCp("guard reader: state "+STR$st%+", kind "+STR$fk%+", FSR &"+STR$~fsr%+" (status &"+STR$~((fsr% AND 15) OR ((fsr% >> 6) AND 16))+"), FAR &"+STR$~far%+", fault word &"+STR$~!fw%)
IF st%<>5 OR fk%<>4 OR far%<>blk% OR !fw%<>ch% THEN ok%=FALSE
SYS "XMWC_ThreadFree",ch%
SYS "ARMEABISupport_MMapOp",1,blk%,65536
SYS "XARMEABISupport_AbortOp",3
ENDPROC

DEF PROCtprw
LOCAL t%,n%,st%,s%
n%=nw%+2
FOR t%=0 TO n%-1
  a%=ag%(t% MOD (nw%+2)) : a%!4=80+t% : a%!12=20000 : a%!16=-1
  SYS "MWC_ThreadCreate",entry%,a%,a%!28,0,0 TO h%(t%)
NEXT
t0%=TIME : REPEAT : PROCwait(2) : s%=0 : FOR t%=0 TO n%-1 : SYS "MWC_ThreadInfo",h%(t%) TO st% : IF st%>=3 THEN s%+=1
NEXT : UNTIL s%=n% OR TIME-t0%>1000
FOR t%=0 TO n%-1
  SYS "MWC_ThreadInfo",h%(t%) TO st%,res%,fk%,fsr%,far%,fpc%,sl%,mg%
  PROCp("thread "+STR$t%+": state "+STR$st%+", TPIDRURW wrong after "+STR$ag%(t%)!16+" of 20000 switches, slices "+STR$sl%+", moves "+STR$mg%+FNfault)
  IF st%<>3 OR ag%(t%)!16<>0 THEN ok%=FALSE
  SYS "XMWC_ThreadFree",h%(t%)
NEXT
ENDPROC

DEF PROCtimed
LOCAL t%,ms%(),fr%,w%,s%,r%,el%,lo%,hi%,fw%,ch%
SYS "MWC_Info" TO ,,fr%
DIM ms%(4) : ms%(0)=20 : ms%(1)=50 : ms%(2)=100 : ms%(3)=2000 : ms%(4)=-1
DIM w% 8 : !w%=0 : DIM fw% 4 : !fw%=0
FOR t%=0 TO 4
  a%=ag%(t%) : a%!4=95 : a%!8=w% : a%!20=0 : a%!16=-9
  IF ms%(t%)<0 THEN a%!12=-1 ELSE a%!12=(fr% DIV 1000)*ms%(t%)
  SYS "MWC_ThreadCreate",entry%,a%,a%!28,0,0 TO h%(t%)
NEXT
PROCwait(10)
SYS "MWC_FutexWake",w%,1 TO r%
PROCp("woke "+STR$r%+" waiter(s) early from core 0")
t0%=TIME : REPEAT : PROCwait(2) : s%=0 : FOR t%=0 TO 4 : SYS "MWC_ThreadInfo",h%(t%) TO st% : IF st%>=3 THEN s%+=1
NEXT : UNTIL s%=5 OR TIME-t0%>400
FOR t%=0 TO 4
  a%=ag%(t%) : SYS "MWC_ThreadInfo",h%(t%) TO st%,res%
  el%=a%!20 DIV (fr% DIV 1000)
  PROCp("wait "+STR$ms%(t%)+" ms: state "+STR$st%+", returned "+STR$a%!16+", took "+STR$el%+" ms")
  IF st%<>3 THEN ok%=FALSE
  IF t%<3 AND (a%!16<>4 OR el%<ms%(t%) OR el%>ms%(t%)+5) THEN ok%=FALSE
  IF t%=3 AND (a%!16<>0 OR el%>300) THEN ok%=FALSE
  IF t%=4 AND (a%!16<>4 OR el%>2) THEN ok%=FALSE
  SYS "XMWC_ThreadFree",h%(t%)
NEXT
SYS "MWC_ReadCounter" TO lo%,hi%
PROCp("MWC_ReadCounter &"+STR$~hi%+STR$~lo%)
SYS "MWC_SetFaultWord",fw%
a%=ag%(nw%+1) : a%!4=99 : SYS "MWC_ThreadCreate",entry%,a%,a%!28,0,0 TO ch%
t0%=TIME : REPEAT : PROCwait(1) : SYS "MWC_ThreadInfo",ch% TO st% : UNTIL st%>=3 OR TIME-t0%>300
PROCp("crasher &"+STR$~ch%+": state "+STR$st%+", fault word &"+STR$~!fw%)
IF st%<>5 OR !fw%<>ch% THEN ok%=FALSE
SYS "XMWC_ThreadFree",ch%
ENDPROC

REM UnixLib's vfork/system: its own handler goes over MWC's chain, then
REM Park/Resume; MWC must chain again, so exiting without MWC_TaskExit still
REM stops the threads (checked with *MWCInfo after the program ends)
DEF PROCrechain
LOCAL h0%,r0%,h1%,r1%,h2%,r2%
SYS "OS_ChangeEnvironment",11,0,0,0 TO ,h0%,r0%
a%=ag%(nw%+1) : a%!4=98 : SYS "MWC_ThreadCreate",entry%,a%,a%!28,0,0 TO h%(nw%+1)
a%=ag%(nw%) : a%!4=98 : SYS "MWC_ThreadCreate",entry%,a%,a%!28,0,0 TO h%(nw%)
SYS "OS_ChangeEnvironment",11,0,0,0 TO ,h1%,r1%
SYS "OS_ChangeEnvironment",11,h0%,r0%,0
SYS "MWC_Park" : SYS "MWC_Resume"
SYS "OS_ChangeEnvironment",11,0,0,0 TO ,h2%,r2%
PROCp("exit handler: before MWC &"+STR$~h0%+", MWC's &"+STR$~h1%+", after the switch and Resume &"+STR$~h2%)
IF h1%=h0% OR h2%<>h1% OR r2%<>r1% THEN ok%=FALSE
t0%=TIME : REPEAT : UNTIL TIME-t0%>10
PROCp("ending without MWC_TaskExit, 2 spinners running, spins "+STR$sh%!288)
ENDPROC

REM MWC_TaskExit while the program's own handler is in force must leave it alone
DEF PROCnotmine
LOCAL h0%,r0%,h1%,h2%,r2%
SYS "OS_ChangeEnvironment",11,0,0,0 TO ,h0%,r0%
a%=ag%(nw%+1) : a%!4=98 : SYS "MWC_ThreadCreate",entry%,a%,a%!28,0,0 TO h%(nw%+1)
SYS "OS_ChangeEnvironment",11,0,0,0 TO ,h1%
SYS "OS_ChangeEnvironment",11,h0%,r0%,0
SYS "MWC_TaskExit"
SYS "OS_ChangeEnvironment",11,0,0,0 TO ,h2%,r2%
PROCp("exit handler: before &"+STR$~h0%+", MWC's &"+STR$~h1%+", after the switch and TaskExit &"+STR$~h2%)
IF h1%=h0% OR h2%<>h0% OR r2%<>r0% THEN ok%=FALSE
ENDPROC

DEF PROCquit
sh%!292=0 : PROCstart(nw%)
a%=ag%(nw%+1) : a%!4=98 : SYS "MWC_ThreadCreate",entry%,a%,a%!28,0,0 TO h%(nw%+1)
PROCwait(20)
PROCp("quitting with "+STR$(nw%+1)+" threads running (handles &"+STR$~h%(0)+"...)")
ENDPROC

DEF PROCnewapp
sh%!292=0
a%=ag%(nw%+1) : a%!4=98 : SYS "MWC_ThreadCreate",entry%,a%,a%!28,0,0 TO h%(nw%+1)
a%=ag%(nw%) : a%!4=98 : SYS "MWC_ThreadCreate",entry%,a%,a%!28,0,0 TO h%(nw%)
t0%=TIME : REPEAT : UNTIL TIME-t0%>20
PROCp("ending (not a Wimp task) with 2 spinners running, spins "+STR$sh%!288)
ENDPROC

DEF PROCp(r$)
PRINT r$
IF fh% THEN BPUT#fh%,r$
last$=r$
ENDPROC

DEF FNok(o%)
IF o% THEN ="pass"
="FAIL"

DEF PROCerr
LOCAL e$
e$="error: "+REPORT$+" at "+STR$ERL
PRINT e$
IF fh% THEN BPUT#fh%,e$ : CLOSE#fh% : fh%=0
SYS "XOS_SetVarVal","MWC$Test2Res",e$,LEN e$,0,4
IF task% THEN SYS "XWimp_CloseDown",task%,&4B534154
ENDPROC
