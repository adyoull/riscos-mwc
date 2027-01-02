MWC on the Titanium: test 7 (2 January 2027)
============================================

MWC 1.36, itself a test version, for the Elesar Titanium. This version has
never run on a real one. It may freeze the computer, so save your work first.

MWC is by Andrew Youll. The Titanium port is by Martin Eastwood, who got
MWC 1.21 running on a real Titanium. Everything since then, and this kit, is
by Andrew Youll and is new and untried. Credits has the whole list.

Only one multicore module may be loaded. That includes MWC-Power, MWC-Ti,
SMPLib and SMPHelper. Don't load this one at start-up.

Copy the MWCTi folder to the Titanium's own disc, so that the logs are kept.
SWITCH THE TITANIUM OFF AND ON before step 1.

1. Double-click Step1. It loads MWC and runs six busy threads for a second.
   LogSlice should end in PASS.
2. If it did, double-click Step2. It takes a minute or two. In the MWCJobs
   folder, LogB, LogBX, LogC and LogCX should each end in PASS.
3. Double-click Step3, and leave the computer alone for about a minute. It
   times the same work on core 0, on the second core, and on both. LogTime
   should end in PASS.
4. Double-click Step4, two programs that use UnixLib (they need the
   SharedUnixLibrary module). LogErr should end in PASS, LogSwit in "passed".
5. Double-click Step5 and run !Cores. Use the desktop as usual for a while
   with Step5 running: a Mandelbrot in a window, drawn twice by the second
   core. The two times it shows should be about the same.

Please send back:
- every file whose name begins with Log, here and in MWCJobs;
- the RISC OS version, and which ROM it is if it isn't ROOL's.

LogInfo matters most, even if a later step fails.

If it freezes, note which step it was, take a photo of the screen, and switch
off and on. If an error box appears, its words are what we need. "Abort on
data transfer" at step 1 is one we'd like to know about: MWC writes one of
TI's registers that we couldn't try.

TO FINISH: SWITCH OFF AND ON. Don't use Restart, as the computer can freeze.
(With Martin's ROM, Ti549G20, *MWCReset restarts it safely.)

Copyright (c) 2026-2027 Andrew Youll. MIT licence. Additions by Martin
Eastwood. There is no warranty.
