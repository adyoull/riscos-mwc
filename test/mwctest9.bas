REM MWCTest9: MWC 0.13's pc sampler and closed-down note. A Wimp task that
REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
REM keeps core 0: 3 s after its first Wimp_Poll, then Wimp_CloseDown and
REM 3 s more. *MWCInfo (by TestAgent) during each should show samples in
REM BASIC's code, and the second the note. Start it single-tasking (run).
DIM b% 256
SYS "Wimp_Initialise",310,&4B534154,"MWCTest9" TO ,t%
SYS "Wimp_Poll",0,b%
T%=TIME : A%=0
REPEAT A%+=1 : UNTIL TIME-T%>300
SYS "Wimp_CloseDown",t%,&4B534154
T%=TIME
REPEAT A%+=1 : UNTIL TIME-T%>300
