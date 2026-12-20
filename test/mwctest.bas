REM MWC 0.01 test: MWCTest [threads]. Loads MWC if it isn't loaded, runs
REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
REM <threads> (default 6) copies of mjob on the worker cores through MWC's
REM SWIs (futex mutex and barrier, a SWI through core 0, the thread pointer,
REM the counter), then a thread that faults and one that is killed.
REM Output: SDFS::ePic.$.Test.MWC.out and MWC$TestRes. Multicore, 2026-11-30.
ON ERROR PROCerr : END
d$="SDFS::ePic.$.Test.MWC."
fh%=0
SYS "OS_GetEnv" TO cmd$
WHILE RIGHT$(cmd$,1)=" " : cmd$=LEFT$(cmd$,LEN cmd$-1) : ENDWHILE
nt%=VAL(MID$(cmd$,INSTR(cmd$," ",LEN cmd$-3)+1)) : IF nt%<1 OR nt%>14 THEN nt%=6
SYS "XOS_Module",18,"MWC" TO ;f%
IF f% AND 1 THEN SYS "OS_Module",1,d$+"MWC"
SYS "MWC_Info" TO ver%,nw%,freq%,alo%,ahi%,acs%,tpr%,chunk%
DIM buf% 256, jb% 2048
SYS "OS_File",16,d$+"mjob",jb%,0
SYS "OS_SynchroniseCodeAreas",1,jb%,jb%+2047
entry%=jb%+!jb%
iters%=20000 : spin%=20
DIM sh% 320 : FOR i%=0 TO 316 STEP 4 : sh%!i%=0 : NEXT
sh%!16=nt% : sh%!20=iters% : sh%!24=spin%
DIM ag%(nt%+1), sk%(nt%+1), h%(nt%+1)
FOR t%=0 TO nt%+1
  DIM a% 8 : a%!0=sh% : a%!4=t% : ag%(t%)=a%
  DIM k% 16400 : sk%(t%)=(k%+16384) AND NOT 7
NEXT
ag%(nt%)!4=99 : ag%(nt%+1)!4=98
SYS "Wimp_Initialise",310,&4B534154,"MWC test",0 TO ,task%
fh%=OPENOUT(d$+"out")
PROCp("MWC_Info: version "+STR$ver%+", "+STR$nw%+" worker cores, timer "+STR$freq%+" Hz, chunk &"+STR$~chunk%+", anchor &"+STR$~alo%+" at "+STR$acs%+" cs")
t0%=TIME
FOR t%=0 TO nt%-1 : SYS "MWC_ThreadCreate",entry%,ag%(t%),sk%(t%),0,&1000+t% TO h%(t%) : NEXT
polls%=0
REPEAT
  SYS "Wimp_Poll",0,buf% : polls%+=1
  dn%=0 : FOR t%=0 TO nt%-1 : SYS "MWC_ThreadInfo",h%(t%) TO st% : IF st%>=3 THEN dn%+=1
  NEXT
UNTIL dn%>=nt% OR TIME-t0%>3000
el%=TIME-t0%
ok%=(dn%>=nt%) AND sh%!4=nt%*iters% AND sh%!8=nt%
PROCp("threads: "+STR$nt%+" x "+STR$iters%+" locked increments; done "+STR$dn%+" in "+STR$el%+" cs ("+STR$polls%+" polls); counter "+STR$sh%!4+" (expected "+STR$(nt%*iters%)+"), contended "+STR$sh%!28)
FOR t%=0 TO nt%-1
  SYS "MWC_ThreadInfo",h%(t%) TO st%,res%,fk%,fsr%,far%,fpc%,sl%,mg%
  r$="thread "+STR$t%+": state "+STR$st%+" result "+STR$res%+" slices "+STR$sl%+" moves "+STR$mg%
  r$+=" after "+STR$sh%!(32+t%*4)+" mono "+STR$sh%!(96+t%*4)+" tp &"+STR$~sh%!(160+t%*4)+" cntvct &"+STR$~sh%!(224+t%*4)
  IF st%<>3 OR res%<>1000+t% OR sh%!(160+t%*4)<>&1000+t% OR sh%!(96+t%*4)=0 THEN ok%=FALSE
  PROCp(r$)
NEXT
SYS "OS_ReadMonotonicTime" TO now%
PROCp("monotonic time on core 0 now "+STR$now%)
REM a thread that faults
SYS "MWC_ThreadCreate",entry%,ag%(nt%),sk%(nt%),0,0 TO h%(nt%)
t0%=TIME : REPEAT : SYS "Wimp_Poll",0,buf% : SYS "MWC_ThreadInfo",h%(nt%) TO st% : UNTIL st%>=3 OR TIME-t0%>500
SYS "MWC_ThreadInfo",h%(nt%) TO st%,res%,fk%,fsr%,far%,fpc%
PROCp("crasher: state "+STR$st%+" kind "+STR$fk%+" FSR &"+STR$~fsr%+" FAR &"+STR$~far%+" pc &"+STR$~fpc%+" (code at &"+STR$~jb%+")")
IF st%<>5 OR far%<>&1FFF0000 THEN ok%=FALSE
REM a thread that's killed
SYS "MWC_ThreadCreate",entry%,ag%(nt%+1),sk%(nt%+1),0,0 TO h%(nt%+1)
t0%=TIME : REPEAT : SYS "Wimp_Poll",0,buf% : UNTIL TIME-t0%>30
s1%=sh%!288
SYS "MWC_Kill",h%(nt%+1) TO n%
SYS "MWC_ThreadInfo",h%(nt%+1) TO st%,,,,,,sl%
s2%=sh%!288 : t0%=TIME : REPEAT : UNTIL TIME-t0%>5 : s3%=sh%!288
PROCp("spinner: stopped "+STR$n%+", state "+STR$st%+", slices "+STR$sl%+", spins "+STR$s1%+" -> "+STR$s2%+" -> "+STR$s3%)
IF st%<>4 OR s2%<>s3% OR s1%=0 THEN ok%=FALSE
FOR t%=0 TO nt%+1 : SYS "XMWC_ThreadFree",h%(t%) : NEXT
PROCp(FNok(ok%)+": "+STR$nt%+" threads, counter "+STR$sh%!4+"/"+STR$(nt%*iters%)+", "+STR$el%+" cs, crasher and spinner")
SYS "OS_SetVarVal","MWC$TestRes",last$,LEN last$,0,4
CLOSE#fh% : fh%=0
SYS "Wimp_CloseDown",task%,&4B534154
END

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
SYS "XOS_SetVarVal","MWC$TestRes",e$,LEN e$,0,4
ENDPROC
