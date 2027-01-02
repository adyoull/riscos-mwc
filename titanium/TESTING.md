# Testing MWC 1.36 on a Titanium (test 7)

**The easy way is the kit:** `kit/` has steps to double-click, and `kit/ReadMe.txt`. What follows is the same by hand, with more detail.

**A test build: save your work first.** It hasn't run on a Titanium. It is based on Martin Eastwood's MWC-Power 1.21, which has.

**Only one multicore module at a time.** With two, the hardware won't work properly and RISC OS will crash. That includes MWC-Power, MWC-Ti, SMPLib and SMPHelper.

1. Switch the Titanium off and on.
2. Copy `dist/test/MWC-Ti,ffa` to the Titanium as a module (type `Module`, &FFA).
3. At the star prompt, in its folder:

       Set MWC$TiTrial 549
       RMLoad MWC-Ti
       Unset MWC$TiTrial
       MWCInfo

   If `RMLoad` gives "Abort on data transfer", please say so: MWC writes one of TI's registers (erratum i878) that we couldn't try. Then switch off and on.

   Don't load it at start-up. `MWC$TiTrial` only says that you mean to try it.
4. Send the whole of `*MWCInfo`'s output: `MWCInfo { > MWCInfoTxt }`.
5. Look for "core 0's doorbell" in it. "line 159" means the worker core can call core 0 at once; "none, the ticker" means it waits for the clock tick, and the step number says why. Either is safe.
   Look at its "Counter" line too: the measured rate should be close to the one in use, "core 1's less core 0's" a small number, and bit 18 of NSACR set (so its fourth digit from the left, of eight, is 4 to 7 or C to F).
6. Run `jobs/MWCJobs` (`RunBASIC`, `RunC`, then `Test`).
   `kit/Timing` times the same work on core 0, on the second core and on both.
7. Then a program that uses UnixLib's threads, which hasn't been tried on a Titanium: FFmpeg, for example, with `Set UnixLib$MWC 1` first. It needs UnixLib 5.0.3.22 or later. Look in `*MWCInfo` afterwards for threads that ran on core 1, and for faults.
8. **To restart:**
   - **With Martin's ROM** (RISC OS 5.49 with TiPCIFix 0.20, Ti549G20): use `*MWCReset` and nothing else. Any other restart can hang the machine if core 1 doesn't stop. If it says it was cancelled, let any running jobs finish and try again. If it still won't, save your work and switch off and on.
   - **With any other ROM:** switch off and on. Martin found that earlier ROMs froze on a restart. Ti549G20 isn't in his download.
   - TI lists a fault like that in the chip: memory can hang after a warm restart (erratum i729). So if a restart ever freezes, it may not be MWC's doing; switch off and on.

Copyright (c) 2026 Andrew Youll. MIT licence. Additions by Martin Eastwood.
