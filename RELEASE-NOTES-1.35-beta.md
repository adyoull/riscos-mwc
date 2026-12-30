# MWC 1.35 beta (30 December 2026)

## What's changed since the 1.27 beta

- **Big programs with threads no longer slow the whole machine down** (Pi 4 and
  i.MX6). When RISC OS moved memory or gave it to the graphics driver, MWC could
  spend a long time on each page. With four tabs open in the Strada web browser on
  a Pi 4, one click took 21 seconds with a test build, and changing tabs 11. (1.27
  has the same fault, but we didn't time it.) Now the slowest click took 2.8
  seconds, and changing tabs a quarter of a second.
- **A program's thread gets the right error** when a RISC OS call fails (every machine).
  Now and then it could be given another call's error instead. Strada saw sockets
  fail with "No such file or directory", for one.
- **You can move `!Cores` without stopping MWC.** MWC itself now lives in
  `!Boot.Resources`, and the `!Cores` that shows the cores can go anywhere else.
  **This makes updating different this time: see below.**
- **i.MX6 (ARMX6): the processor runs slower while a program uses the other cores:
  852 MHz, down from 948.** With all four cores and the graphics chip working
  hard together, the board's supply voltage dips ("brown-outs"), and that can
  crash programs. We saw dips at 948 and 900 MHz, and none at 852. Programs that
  use MWC are about 10% slower for it. Full speed, 1020 MHz, comes back about
  a second after the last such program stops. Pi 4 speeds don't change.
- **If a program crashes, MWC tidies up after it.** Its threads end, and its memory
  in MWC is given back when the next program starts. Before, a crash
  inside a call for a thread could leave a stuck thread behind, or make the
  next program's threads fail.
- **RISC OS on Linux: after such a crash, every other program's threads could stop**
  getting answers from RISC OS until a restart. That's mended.
- **A rarer fault** in how MWC keeps track of a program's memory, found by reading
  the code, is mended. It hadn't been seen to happen.

**`!Cores` 0.6.4:** if MWC isn't loaded, it says why and what to copy.

**Speed:** programs run at the same speed as with 1.27 on a Pi 4. On an ARMX6 they're 7 to
11% slower, from the clock change above. Making a thread takes 1 or 2 millionths of a second longer. `Docs.docs.BENCHMARKS/md` has the figures.

**For programmers:** the interface is the same as 1.20's to 1.27's (level 17), and
nothing needs changing or building again. A failed call's error is now the thread's
own copy, good until its fourth failed call after that. MWCJobs has a new example for DDE C's `float`
and `double`, with Stuart Swales' apcs_softpcs library. `Docs.CHANGELOG/md` has
the details.

**Tested on** a Pi 4, an ARMX6 and RISC OS on Linux (5.31-62, in the QEMU emulator). The Pi 4 and
ARMX6 tests used 1.34, a test build with the same code.
There were no releases between 1.27 and 1.35: those were tests.

## Updating from an earlier beta

**MWC has moved, so there are three things to copy, not one.**

1. Quit `!Cores` and any program that uses MWC.
2. Copy `Resources.!Cores` from the zip into `!Boot.Resources`. This is MWC itself. **Leave it there.**
3. Copy `Utilities.!Cores` from the zip over your old `!Cores` in `Utilities`, or put it
   anywhere else except `!Boot.Resources`. This one shows the cores.
4. Copy `PreDesk-MWC` over the old one in `!Boot.Choices.Boot.PreDesk`. If your old start-up
   file for MWC has another name, delete it.
5. **ARMX6: if you had put `Set MWC$ClockCap 948` in the old file, leave it out,** or you won't
   get the new, safer speed.
6. Restart. On an ARMX6, shut down, then switch it off and on.

You can delete the `Modules` folder in your old `Utilities.!Cores`.

## What MWC is

**MWC (MultiWorkerCores) lets RISC OS programs use a multicore machine's other
cores, on the stock ROM.** RISC OS, the desktop and every task stay on core 0.
Programs that ask to can run threads on cores 1 to 3 (just core 1 on a dual-core
CPU). MWC manages those threads pre-emptively, with priorities, while RISC OS
itself stays co-operative.

**Only one multicore module at a time.** Don't run MWC at the same time as any
other module that uses the processor's other cores. They can't share them: the
hardware won't work properly, and RISC OS will crash. To change from one to
another, swap them in your boot sequence and restart.

A program written for a different multicore module gets no cores from MWC. An
MWC program still runs with that module, but on one core.

This is the seventh beta. It has been tested on two machines and in an emulator;
it needs trying on more. Keep a copy of anything you'd miss, and be ready to
restart the machine.

## Machines

| Machine | Tested on |
|---|---|
| Raspberry Pi 4, 400, CM4 (RISC OS 5.30/5.31) | One Pi 4 |
| i.MX6 Quad, Dual, DualLite and Solo boards | One ARMX6 (i.MX6 Quad) |
| RISC OS on Linux | 1.24, 1.27 and 1.35 in an emulator (QEMU) only; earlier versions on a Pi 4 too |

**It isn't for a Raspberry Pi 2 or 3, a Zero 2, or any other board,** and refuses
to load there. The 1.18 beta didn't check, so don't use that one on them.

## What's in the zip

- **`Resources.!Cores`**: MWC itself, a module for each kind of machine. It goes in
  `!Boot.Resources`.
- **`Utilities.!Cores`**: shows each core's load, tasks, threads and memory. It goes
  in `Utilities`, or anywhere except `!Boot.Resources`.
- **`PreDesk-MWC`**: loads MWC at start-up.
- **`MWCJobs`**: a small library for DDE C (ready to link), GCC C and BBC BASIC
  programs, with demos and a developer guide.
- **`Docs`**: the developer guides, the interface and the change log.

## Try it without installing

1. Copy the zip's `Resources`, `Utilities` and `MWCJobs` folders somewhere on your disc.
2. In `Resources`, hold Shift, open `!Cores`, and double-click `LoadMWC`.
3. Open the `!Cores` in `Utilities`. It shows the worker cores.
4. Open `MWCJobs` and run `RunBASIC` or `RunC`. The title bar shows the time on
   one core and then on all of them.

A restart removes it. `*RMKill MWC` does too, if no program is using it.

## Install

1. Copy `Resources.!Cores` into `!Boot.Resources`, and leave it there.
2. Copy `Utilities.!Cores` into `Utilities`.
3. Copy `PreDesk-MWC` into `!Boot.Choices.Boot.PreDesk`.
4. Restart. On an ARMX6, switch it off and on (see below).

**To remove it,** delete `PreDesk-MWC` from there and restart.

## What uses it

A program has to ask for the other cores, so existing programs run as before.

- **Programs built with UnixLib 5.0.3.13 or later** that turn it on (Reel and
  Strada do), or that are started after `*Set UnixLib$MWC 1`.
- **C and C++ programs should be linked with UnixLib 5.0.3.19 or later** (see
  Known problems).
- **Your own programs:** see `Docs`, or `MWCJobs` for DDE C and BASIC.

On a Pi 4, `ffmpeg` decoded 1080p AV1 at 56 frames a second instead of 23. The
MWCJobs demos draw 3.0 times as fast on three worker cores as on one, on the
Pi 4 and the ARMX6.

## Known problems

- **ARMX6: the CPU runs at 852 MHz while a program uses the other cores,**
  not 1020. With four busy cores and the graphics chip at higher speeds, its supply voltage
  dips and programs can crash. Only one board has been tried. If a program
  using MWC crashes on yours, take the bar off the `Set MWC$ClockCap 792` line in
  `PreDesk-MWC`. `*MWCVoltage` counts the dips, and `Docs.README/md` has the
  measurements.
- **ARMX6: programs that don't use MWC still run at full speed,** and can crash
  there with or without MWC.
- **ARMX6: don't restart it from the desktop with MWC loaded. Shut down, then
  switch it off and on.** A restart hung with 1.17 and 1.18. Later versions have a
  change meant to cure it, but it hasn't been shown to. The cause isn't known.
- **`*Copy` can crash RISC OS.** An ARMX6 did it while we were testing, and probably the Pi 4. From
  reading RISC OS's source, it isn't MWC: `*Copy` goes wrong when "Next" in the Task Manager (the memory a new
  program is given) is 0. If yours is, set it to 640K: `*WimpSlot -next 640K`.
- **Programs linked with an older UnixLib** have faults that a newer MWC
  can't mend. They have to be linked again with
  [a newer one](https://github.com/adyoull/riscos-unixlib/releases):
  - before 5.0.3.19, `pthread_join` can wait for ever for a thread that ended
    without `pthread_exit` (rare), and a program whose code is outside its slot
    can lose its memory in `Wimp_Initialise`, which stops the desktop;
  - before 5.0.3.18, a thread that crashes as it starts can go unreported, and
    the program wait for ever;
  - before 5.0.3.17, `pthread_join` can wait for ever;
  - before 5.0.3.17, a thread reading files without a pause can hold up the program's main
    thread, and the desktop with it;
  - before 5.0.3.17, `poll` and `select` on a worker core can come back about 20 ms late.
- **A program that quits while its threads are busy** can freeze the desktop or upset other
  programs, if it was linked with UnixLib 5.0.3.21 or earlier. Seen on RISC OS on Linux.
  UnixLib 5.0.3.22 mends it (a test version so far).
- **RISC OS on Linux before RISC OS 5.31-50:** after a few dozen threads have
  come and gone, no program can make more until RISC OS is restarted. It happens
  with or without MWC. Updating RISC OS on Linux mends it.
- **USB:** both test machines stopped inside RISC OS's USBDriver module on 22
  December, when a KVM switch they share changed over, and the ARMX6 did again on 30
  December. The Pi 4 has done it with MWC not loaded, so MWC isn't needed to cause it.
- **Pi 4: the desktop locked up once with a test version** (30 December), as a test
  program started. The cause isn't known. The same test has run on 1.32 and 1.34 since, with no trouble.
- **ARMX6: one test program ended with "Illegal Instruction", once,** in about
  40 runs, with 1.24. It hasn't come back, and the cause isn't
  known. If a program of yours does it, please report it with all the registers.
- **`!Cores`:** opening its icon bar menu froze the ARMX6's desktop once, on 20
  December, with an earlier version. The cause wasn't found.
- **RISC OS on Linux: `MRS CPSR` on a worker** can stop the thread with an
  "undefined instruction" fault. RISC OS on Linux changes that instruction as a
  program loads, into one that only works on core 0. It's
  rare in programs: UnixLib's `_swix` isn't affected.
- **RISC OS on Linux:** thread priorities share time by weight, not strictly.
- **Limits:** 255 threads at once. `Wimp_Poll` can't be called from a worker
  thread.

## Reporting a problem

Please give the machine, the RISC OS version, what you were running, and the
output of `*MWCInfo` if the machine still answers. Say if it still happens
after a restart with MWC not loaded.

## Files

The modules in `Resources.!Cores.Modules`, all version 1.35, interface level 17:

| Module | MD5 |
|---|---|
| `Pi4` | c0402920687d60de3ccb1059033fbcc3 |
| `iMX6` | a21ee4652bea1da862c8d1533d762dbd |
| `Linux` | 0ac4da4795aa01c2bb6333eadb530e97 |

Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). There is no
warranty.
