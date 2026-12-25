REM > MWCTest53  Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
REM MWC 1.21: *MWCInfo's lines about late aborts. Puts made-up records in the
REM worker cores' data, for *MWCInfo to print, then clears them. No aborts happen.
SYS "MWC_Info" TO v%
IF v%<121 THEN PRINT "Needs MWC 1.21":END
SYS "OS_Module",18,"MWC" TO ,,,mc%,pw%
f$="<MWCTest53$Out>"
SYS "XOS_CLI","MWCInfo { > "+f$+"1 }"
wb%=0:f%=OPENIN(f$+"1")
REPEAT l$=GET$#f%:p%=INSTR(l$,"worker block &"):IF p% THEN wb%=EVAL("&"+MID$(l$,p%+14,8))
UNTIL wb%<>0 OR EOF#f%:CLOSE#f%
IF wb%=0 THEN PRINT "No worker block":END
SYS "MWC_ReadCounter" TO lo%,hi%
FOR c%=1 TO 3 STEP 2:d%=wb%!(16+4*c%)
IF d%!44=0 OR d%!48<>c% THEN PRINT "Not a core's data":END
d%!312=&1406:d%!316=lo%:d%!320=hi%:d%!324=&20031FB4:d%!328=&3CA03A0C:$(d%+332)="old thread"+CHR$0:d%!308=2
IF c%=3 THEN d%!352=&1406:d%!356=lo%:d%!360=hi%:d%!364=1:d%!368=&20030000:d%!372=&3CA03A0C:$(d%+376)="fifteen letters"+CHR$0:d%!392=0:d%!348=1
IF c%=1 THEN d%!420=&1406:d%!424=lo%:d%!428=hi%:d%!432=&20030000:d%!436=&3CA03A0C:$(d%+440)="leaver"+CHR$0:d%!416=1
NEXT
SYS "XOS_CLI","MWCInfo { > "+f$+"2 }"
FOR c%=1 TO 3 STEP 2:d%=wb%!(16+4*c%):FOR a%=304 TO 452 STEP 4:d%!a%=0:NEXT:NEXT
SYS "XOS_CLI","MWCInfo { > "+f$+"3 }"
PRINT "MWCTest53 done"
