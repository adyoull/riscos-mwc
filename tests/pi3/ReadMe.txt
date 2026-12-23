MWC on the Raspberry Pi 3: test 1 (23 December 2026)
====================================================

MWC 1.19 test. It has never run on a Pi 3: this is the first try. It may
freeze the machine, so save your work, and don't use an SD card with
anything on it you'd miss. Don't put it in the boot sequence yet.

No other multicore module may be loaded, and no other version of MWC.

Copy the MWCPi3 folder to the SD card first (not a network share), so that
the logs are kept.

1. Double-click Step1. It loads MWC and runs six busy threads for a second.
   Open LogSlice: it should end in PASS.
2. If it did, double-click Step2. It takes a minute or so. LogB, LogBX, LogC
   and LogCX in MWCJobs should all end in PASS.
3. Double-click Step3: a Mandelbrot in a window. The title bar shows the time
   on one worker core, then on all three. A photo or a note of it, please.
4. Run !Cores to see the three worker cores.

To take MWC out: quit !Cores and the demo, then restart.

Please send back:
- LogInfo, LogSlice and LogEnd, and the four logs in MWCJobs;
- the two times from step 3;
- which Pi it is (3B, 3B+ or 3A+) and the RISC OS version.

If it freezes, note which step it was, take a photo of the screen, and switch
off and on. If "MWC: ..." appears in an error box, its words are what we need.

Copyright (c) 2026 Andrew Youll. MIT licence. There is no warranty.
