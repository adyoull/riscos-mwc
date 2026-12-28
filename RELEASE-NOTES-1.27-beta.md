# MWC 1.27 beta (28 December 2026)

## What's changed since the 1.24 beta

- **The other cores no longer stop for good if RISC OS crashes while it's moving
  memory.** On 1.24 and earlier, programs could be unable to use them again until a
  restart, and stayed blank or waited for ever. Now they carry on after 3 seconds.
  RISC OS itself has gone wrong by then, so save your work and restart. We tested
  this by imitating the crash; 1.27 hasn't met a real one yet. (Pi 4 and i.MX6)
- **RISC OS on Linux: a program's thread could be stopped by mistake** when two
  threads used new memory at the same moment. One more case of this is cured.
  Thanks to David Sharp.
- **i.MX6, for driver writers:** `MWC_CacheOp` 2 on more than 256 MB is refused
  before it does anything. Before, it could lose data. No program is known to
  have done it.
- **`*MWCInfo`** (Pi 4 and i.MX6) says when RISC OS hasn't finished moving memory,
  and counts the times MWC gave up waiting.

**Speed:** the same as 1.24, on a Pi 4 and an ARMX6. `Docs.docs.BENCHMARKS/md` has the
figures.

**For programmers:** the interface is the same as 1.20's to 1.24's (level 17), and
nothing needs changing or building again. `Docs.CHANGELOG/md` has the details.

**Coming from 1.21 or earlier?** 1.24 cured a crash in programs that give memory
back, kept two programs' threads out of each other's way, and made stopping a
thread hundreds of times quicker. `Docs.CHANGELOG/md` has the full list.

## Updating from an earlier beta

1. Quit `!Cores` and any program that uses MWC. On RISC OS on Linux this matters
   most: 1.21 and earlier don't stop you replacing it under a running program, which then
   fails.
2. Copy the new `!Cores` over the old one.
3. Restart. On an ARMX6, shut down, then switch it off and on.

`PreDesk-MWC` hasn't changed.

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

This is the sixth beta. It has been tested on two machines and in an emulator;
it needs trying on more. Keep a copy of anything you'd miss, and be ready to
restart the machine.

## Machines

| Machine | Tested on |
|---|---|
| Raspberry Pi 4, 400, CM4 (RISC OS 5.30/5.31) | One Pi 4 |
| i.MX6 Quad, Dual, DualLite and Solo boards | One ARMX6 (i.MX6 Quad) |
| RISC OS on Linux | 1.24 and 1.27 in an emulator (QEMU) only; earlier versions on a Pi 4 too |

**It isn't for a Raspberry Pi 2 or 3, a Zero 2, or any other board,** and refuses
to load there. The 1.18 beta didn't check, so don't use that one on them.

## What's in the zip

- **`!Cores`**: shows each core's load, tasks, threads and memory, and holds
  the MWC module for each kind of machine.
- **`PreDesk-MWC`**: loads MWC at start-up.
- **`MWCJobs`**: a small library for DDE C (ready to link), GCC C and BBC BASIC
  programs, with demos and a developer guide.
- **`Docs`**: the developer guides, the interface and the change log.

## Try it without installing

1. Copy `!Cores` somewhere on your disc and open it by double-clicking.
2. Hold Shift, open `!Cores`, and double-click `LoadMWC`. !Cores then shows the
   worker cores.
3. Open `MWCJobs` and run `RunBASIC` or `RunC`. The title bar shows the time on
   one core and then on all of them.

A restart removes it. `*RMKill MWC` does too, if no program is using it.

## Install

1. Copy `!Cores` to `Utilities`.
2. Copy `PreDesk-MWC` to `!Boot.Choices.Boot.PreDesk`.
3. Restart. On an ARMX6, switch it off and on (see below).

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
- **RISC OS on Linux before RISC OS 5.31-50:** after a few dozen threads have
  come and gone, no program can make more until RISC OS is restarted. It happens
  with or without MWC. Updating RISC OS on Linux mends it.
- **ARMX6: don't restart it from the desktop with MWC loaded. Shut down, then
  switch it off and on.** A restart hung with 1.17. 1.18
  to 1.27 have a change meant to cure it, but a restart with 1.18 didn't come
  back either (24 December). The cause isn't known.
- **ARMX6: the CPU runs at 948 MHz while a program uses the other cores,**
  not 1020. At full speed its supply voltage dips with four busy cores, and
  programs crash. 948 was clean in 15-minute games on the one board tested. If
  a program using MWC crashes on yours, take the bar off the
  `Set MWC$ClockCap 852` line in `PreDesk-MWC`. `Docs.README/md` has the
  measurements and how to check for dips.
- **ARMX6: programs that don't use MWC still run at full speed,** and can crash
  there with or without MWC.
- **USB:** both test machines stopped inside RISC OS's USBDriver module on 22
  December, when a KVM switch they share changed over. The Pi 4 did it again
  with MWC not loaded, so MWC isn't needed to cause it.
- **ARMX6: one test program ended with "Illegal Instruction", once,** in about
  40 runs. 36,000 more thread joins didn't bring it back, and the cause isn't
  known. If a program of yours does it, please report it with all the registers.
- **`!Cores`:** opening its icon bar menu froze the ARMX6's desktop once, on 20
  December, with an earlier version. The cause wasn't found.
- **RISC OS on Linux: `MRS CPSR` on a worker** can stop the thread with an
  "undefined instruction" fault. RISC OS on Linux changes that instruction as a
  program loads, into one that only works on core 0. 1.18 was the same. It's
  rare in programs: UnixLib's `_swix` isn't affected.
- **RISC OS on Linux: a program can crash as it starts,** with "UnixLib detected
  recursion of signal SIGSEGV". In the emulator it happened to one small test
  about once in 25 to 30 runs, with 1.20 and 1.21, and it has been seen
  since. The cause isn't known, and it hasn't been looked for on real hardware.
- **RISC OS on Linux:** thread priorities share time by weight, not strictly.
- **Limits:** 255 threads at once. `Wimp_Poll` can't be called from a worker
  thread.

## Reporting a problem

Please give the machine, the RISC OS version, what you were running, and the
output of `*MWCInfo` if the machine still answers. Say if it still happens
after a restart with MWC not loaded.

## Files

The modules in `!Cores.Modules`, all version 1.27, interface level 17:

| Module | MD5 |
|---|---|
| `Pi4` | 62bdcc16c4440e588b2124d12b83c8a9 |
| `iMX6` | 6e0329f2173893fd2feaeb20aeb02585 |
| `Linux` | 6a7e77c473028e6dc7f7e12c3dcfd548 |

Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). There is no
warranty.
