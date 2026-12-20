REM MWCTest21: MWC 0.41. User mode on core 0 may read the counter (CNTVCT),
REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
REM and it matches MWC's anchor and the OS clock. Output: out21, MWC$Test21Res.
ON ERROR PROCerr : END
d$="SDFS::ePic.$.Test.MWC."
fh%=0 : ok%=TRUE : last$=""
fh%=OPENOUT(d$+"out21")
SYS "MWC_Info" TO ver%,,hz%,alo%,ahi%,acs%,,,lvl%
PROCp("MWC version "+STR$ver%+", interface level "+STR$lvl%+", counter "+STR$hz%+" Hz")
DIM code% 64
P%=code%
[ OPT 2
EQUD &EC510F1E
MOV PC,R14
]
P%=code%+16
[ OPT 2
EQUD &EC510F1E
MOV R0,R1
MOV PC,R14
]
SYS "OS_ReadMonotonicTime" TO c0%
lo%=USR(code%)
hi%=USR(code%+16)
PROCp("CNTVCT read in user mode: &"+STR$~hi%+" "+STR$~lo%)
ul=lo% : IF ul<0 THEN ul=ul+4294967296
ua=alo% : IF ua<0 THEN ua=ua+4294967296
t=(hi%-ahi%)*4294967296+(ul-ua)
e=(c0%-acs%)*(hz%/100)
PROCp("ticks since anchor "+STR$t+", expected from the OS clock "+STR$e)
IF ABS(t-e)>hz%/25 THEN ok%=FALSE
PROCend
END

DEF PROCp(r$)
PRINT r$
IF fh% THEN BPUT#fh%,r$
last$=r$
ENDPROC

DEF PROCend
IF ok% THEN PROCp("pass: core 0 reads the counter in user mode") ELSE PROCp("FAIL")
SYS "OS_SetVarVal","MWC$Test21Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
END
ENDPROC

DEF PROCerr
ok%=FALSE
PROCp("FAIL: error "+REPORT$+" at line "+STR$ERL)
SYS "OS_SetVarVal","MWC$Test21Res",last$,LEN last$,0,4
IF fh% THEN CLOSE#fh% : fh%=0
ENDPROC
