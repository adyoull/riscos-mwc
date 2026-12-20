REM MWCTest10: MWC 0.14's sampler in SVC mode. A Wimp task that keeps
REM Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
REM core 0 for 3 s inside a SWI (INKEY: OS_Byte 129 waits in the kernel).
REM *MWCInfo (by TestAgent) should show "SVC pc" samples. Start it with run.
DIM b% 256
SYS "Wimp_Initialise",310,&4B534154,"MWCTest10" TO ,t%
SYS "Wimp_Poll",0,b%
A%=INKEY(300)
SYS "Wimp_CloseDown",t%,&4B534154
