# MWC 1.20 beta (24 December 2026)

## What's changed since the 1.19 beta

- **Graphics on the i.MX6 can be faster.** MWC has a quick way for graphics
  drivers to clean the caches of all the cores. With EtnaRender 0.39 on an
  ARMX6, showing a whole 1920 x 1080 frame takes 4.3 ms, against 11.7 with MWC
  1.18. A driver has to use it: EtnaRender before 0.39 gains nothing.
- **A possible fault on the i.MX6 is closed.** A worker core could start cleaning
  part of the shared cache while RISC OS was cleaning all of it, which the chip
  doesn't allow. It wasn't seen to go wrong.
- **For programmers:** the interface is level 17, with one new operation
  (`MWC_CacheOp` 4). Programs that work with 1.19 need no change. The developer
  guide says how to hand a short job to another core.

On a Pi 4 and on RISC OS on Linux you'd notice no difference.

**Coming from 1.18?** 1.19 stopped the desktop freezing while a thread on another
core read a large file, and stopped a thread closing someone else's program.
`Docs.CHANGELOG/md` has the full list.

## Updating from an earlier beta

1. Quit `!Cores` and any program that uses MWC.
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

This is the third beta. It has been tested on two machines and in an emulator;
it needs trying on more. Keep a copy of anything you'd miss, and be ready to
restart the machine.

## Machines

| Machine | Tested on |
|---|---|
| Raspberry Pi 4, 400, CM4 (RISC OS 5.30/5.31) | One Pi 4 |
| i.MX6 Quad, Dual, DualLite and Solo boards | One ARMX6 (i.MX6 Quad) |
| RISC OS on Linux | A Pi 4, and in an emulator (QEMU) |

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
- **C and C++ programs should be linked with UnixLib 5.0.3.17 or later** (see
  Known problems).
- **Your own programs:** see `Docs`, or `MWCJobs` for DDE C and BASIC.

On a Pi 4, `ffmpeg` decoded 1080p AV1 at 56 frames a second instead of 23. The
MWCJobs demos draw 3.0 times as fast on three worker cores as on one, on the
Pi 4 and the ARMX6.

## Known problems

- **Programs linked with UnixLib before 5.0.3.17** have faults that a newer MWC
  can't mend. They have to be linked again with
  [5.0.3.17](https://github.com/adyoull/riscos-unixlib/releases) or later:
  - `pthread_join` can wait for ever;
  - a thread reading files without a pause can hold up the program's main
    thread, and the desktop with it;
  - `poll` and `select` on a worker core can come back about 20 ms late.
- **RISC OS on Linux before RISC OS 5.31-50:** after a few dozen threads have
  come and gone, no program can make more until RISC OS is restarted. It happens
  with or without MWC. Updating RISC OS on Linux mends it.
- **ARMX6: don't restart it from the desktop with MWC loaded. Shut down, then
  switch it off and on.** A restart hung with 1.17. 1.18
  to 1.20 have a change meant to cure it, but a restart with 1.18 didn't come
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
- **`!Cores`:** opening its icon bar menu froze the ARMX6's desktop once, on 20
  December, with an earlier version. The cause wasn't found.
- **RISC OS on Linux: `MRS CPSR` on a worker** can stop the thread with an
  "undefined instruction" fault. RISC OS on Linux changes that instruction as a
  program loads, into one that only works on core 0. 1.18 was the same. It's
  rare in programs: UnixLib's `_swix` isn't affected.
- **RISC OS on Linux:** thread priorities share time by weight, not strictly.
- **Limits:** 255 threads at once. `Wimp_Poll` can't be called from a worker
  thread.

## Reporting a problem

Please give the machine, the RISC OS version, what you were running, and the
output of `*MWCInfo` if the machine still answers. Say if it still happens
after a restart with MWC not loaded.

## Files

The modules in `!Cores.Modules`, all version 1.20, interface level 17:

| Module | MD5 |
|---|---|
| `Pi4` | 7eaba217a34a075caaa4e0ddb963e126 |
| `iMX6` | 0133b117c6540d3a42125d8c2dff4e7f |
| `Linux` | 8c93bec6e45eb5813b766b89608571b9 |

Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). There is no
warranty.
