MWC on the Raspberry Pi 3: test 2 (1 January 2027)
==================================================

MWC 1.36 test. It works on an emulated Pi 3 and Pi 2. This is the first try
on a real one. It may freeze the machine, so save your work, and don't use
an SD card with anything on it you'd miss. Don't put it in the boot sequence.

No other multicore module may be loaded, and no other version of MWC. If
you've tried another test of MWC since the machine was started, restart it.

Copy the MWCPi3 folder to the SD card first (not a network share), so that
the logs are kept.

0. Double-click Step0. It only reads what the processor says. LogCheck should
   end in PASS.
1. Double-click Step1. It loads MWC and runs six busy threads for a second.
   LogSlice should end in PASS.
2. If it did, double-click Step2. It takes a minute or two. LogSwit should
   end in "passed", and LogB, LogBX, LogC and LogCX in MWCJobs in PASS.
3. Double-click Step3: a Mandelbrot in a window. The title bar shows the time
   on one worker core, then on all three. A photo or a note of it, please.
4. Run !Cores to see the three worker cores.
5. If all is well: use the desktop as usual for a while with step 3 running
   again, and copy some large files to or from a USB stick.

To take MWC out: quit !Cores and the demo, then restart.

Please send back:
- LogCheck, LogInfo, LogSlice, LogSwit and LogEnd, and the four logs in MWCJobs;
- the two times from step 3;
- which Pi it is (3B, 3B+ or 3A+) and the RISC OS version.

If it freezes, note which step it was, take a photo of the screen, and switch
off and on. If "MWC: ..." appears in an error box, its words are what we need.

Copyright (c) 2026-2027 Andrew Youll. MIT licence. There is no warranty.
