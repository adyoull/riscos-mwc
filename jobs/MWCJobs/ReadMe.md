# MWCJobs

Version 1.35.1 beta, 31 December 2026. For MWC 1.18 or later. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

**New in 1.35.1:** `mwcj_kernel_swi` and `mwcj_kernel_swi_c`, to call SWIs from a job the way the C library's `_kernel_swi` and `_kernel_swi_c` do. Programs that use an older MWCJobs needn't change or be built again.

A small library that lets an ordinary RISC OS program spread its heavy work
over the other cores with MWC. It needs no UnixLib. There's a ready-made library
to link with for the DDE, one C file for GCC, and a library for BBC BASIC.
Without MWC the same program does the same work on core 0.

> Run this function for items 0 to n-1 on every core, and tell me when it's done.

**Only one multicore module at a time.** MWCJobs uses MWC. Don't load any other
module that uses the processor's other cores as well: RISC OS will crash.

## How it works

| Your program (core 0) | The worker cores |
|---|---|
| `start`: makes a job and one thread for each worker core | each thread takes the next item, calls your function, and takes another |
| goes back to `Wimp_Poll`: the desktop carries on | the last item sets the poll word to 1 and wakes anything waiting |
| `poll` on null events says how many items are left | threads end by themselves when the items run out |
| `end` frees it (and stops it early if need be) | |

Items are handed out one at a time, so a core that gets easy ones just does
more of them. The part that runs on the workers is 133 words of ARM code
(`s.mwcjobs`). BASIC has the first 119, without `mwcj_kernel_swi`.

## C

    #include "mwcjobs.h"

    static void row (void *arg, int y) { ... work out row y ... }

    job = mwcj_start (row, &picture, height, 0);      /* returns at once */

    /* on null events */
    if ((left = mwcj_poll (job, 5)) <= 0)
      { mwcj_end (job); ... 0: finished, -1: it crashed ... }

A program with nothing else to do can call `mwcj_wait (job)`, where core 0
helps too. `h.mwcjobs` describes every call.

**With the DDE,** link with the library, `o.MWCJobsLib`. Run `SetPath` once, then:

    cc -c -IC:,MWCJobs: -o o.prog c.prog
    link -aif -o Prog o.prog MWCJobs:o.MWCJobsLib C:o.stubs

**With GCC,** add `c.mwcjobs` to your program. That works with the DDE too.

To be woken instead of polling, pass `mwcj_pollword (job)` to `Wimp_Poll` or
`Wimp_PollIdle` in R3 with mask bit 22 set. The word is in the RMA, as the Wimp
needs; the pointer is 0 if the RMA was full. It isn't set if your function
crashes, so look with `mwcj_poll` now and then as well. Without MWC it's 1 from
the start, which keeps you calling `mwcj_poll`: that's what does the work there.

## BASIC

    LIBRARY "<MWCJobs$Dir>.MWCJobs"
    PROCmwcj_init
    PROCmwcj_start(row%,params%,height%,0)
    REM on null events:
    IF FNmwcj_poll(5)<=0 THEN PROCmwcj_end

`row%` is a routine in BASIC's assembler, called with R0 = `params%` and
R1 = the item. BASIC itself can't run on another core. One job at a time.
The calls are described at the top of the library.

## What the function may do

Calculate, and use VFP or NEON, locks, and a SWI now and then. It may not use
the Wimp, draw, or call `malloc`, `printf` or the C library's file calls.
DDE C's own `float` and `double` don't work there unless the program is built
with [MWCCLib](https://github.com/adyoull/riscos-mwcclib) or Stuart Swales' apcs_softpcs library.
Whole numbers, and VFP from ObjAsm, do. **[The guide](Guide.md) has the rules, and an example of each.**

If the function crashes on a worker core, `poll` and `wait` return -1 and the
program carries on.

## The demo

`RunBASIC` and `RunC` draw the same Mandelbrot set in a window, first with one
worker core and then with all of them, and put both times in the title. Click
in the window for another go. `Test` checks both libraries on this machine and
writes `LogB`, `LogBX`, `LogC` and `LogCX`, which end in PASS or FAIL.

`c.examples` and `ExamplesB` are the guide's examples: floating point, a lock,
SWIs, an error coming back, and sleeping in `Wimp_Poll` until a job is done.

`c.softfp` does its sums in the DDE's own C doubles, with Stuart Swales'
apcs_softpcs library. The library isn't included: `BuildSoftFP` says what to
copy from his `linpack.zip`, and makes `ExamplesS`. `RunSoftFP` runs it.

To build the library and the C programs again: run the DDE's `!SetPaths`, then
`BuildDDE`.

`o.MWCJobsLib`, `MandelC` and `ExamplesC` here were made with the DDE (Norcroft
C 5.97, DDE 32d).

## Measured, 22 December 2026 (MWC 1.18, 640 x 480, up to 2,000 steps a pixel)

The ARMx6 ran at 948 MHz, MWC's limit for it then (852 from 1.35).

| Seconds | 1 worker core | 3 worker cores | Faster |
|---|---|---|---|
| Pi 4, BASIC demo (assembler) | 1.02 | 0.34 | 3.0x |
| Pi 4, C demo (DDE) | 2.57 | 0.86 | 3.0x |
| Pi 4, C test (GCC) | 1.24 | 0.42 | 3.0x |
| ARMx6, BASIC demo (assembler) | 3.69 | 1.23 | 3.0x |
| ARMx6, C demo (DDE) | 5.65 | 1.88 | 3.0x |
| ARMx6, C test (GCC) | 3.61 | 1.20 | 3.0x |

![The BASIC demo on the ARMx6](images/mwcjobs-basic-armx6.png)

![The C demo on the ARMx6](images/mwcjobs-dde-c-armx6.png)

With core 0 helping as well (`mwcj_wait`, which holds the desktop up), four
cores took a quarter of the time: DDE 2.65 to 0.64 s on the Pi 4, and 5.29 to
1.40 s on the ARMx6. The desktop kept running in every other case.

`Test` passes on both machines, and on RISC OS on Linux with and without MWC.
