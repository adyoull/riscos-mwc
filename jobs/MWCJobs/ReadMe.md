# MWCJobs

Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

A small library that lets an ordinary RISC OS program spread its heavy work
over the other cores with MWC. It needs no UnixLib: one C file for the DDE or
GCC, or a library for BBC BASIC. Without MWC the same program does the same
work on core 0.

> Run this function for items 0 to n-1 on every core, and tell me when it's done.

## How it works

| Your program (core 0) | The worker cores |
|---|---|
| `start`: makes a job and one thread for each worker core | each thread takes the next item, calls your function, and takes another |
| goes back to `Wimp_Poll`: the desktop carries on | the last item sets the poll word to 1 and wakes anything waiting |
| `poll` on null events says how many items are left | threads end by themselves when the items run out |
| `end` frees it (and stops it early if need be) | |

Items are handed out one at a time, so a core that gets easy ones just does
more of them. The part that runs on the workers is 67 words of ARM code
(`s.mwcjobs`), the same in C and BASIC.

## C

    #include "mwcjobs.h"

    static void row (void *arg, int y) { ... work out row y ... }

    job = mwcj_start (row, &picture, height, 0);      /* returns at once */

    /* on null events */
    if ((left = mwcj_poll (job, 5)) <= 0)
      { mwcj_end (job); ... 0: finished, -1: it crashed ... }

A program with nothing else to do can call `mwcj_wait (job)`, where core 0
helps too. `h.mwcjobs` describes every call. Add `c.mwcjobs` to your program;
there's nothing else to link.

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

It runs on another core while the desktop runs on core 0, so it should only
calculate.

- No SWIs, files, `malloc` or `printf`. `memcpy`, `memset` and the like are fine.
- **No floating point from the DDE compiler.** Its FPA instructions are emulated
  on core 0 only. Use whole numbers or fixed point, as the demo does. GCC's VFP
  works.
- Two items mustn't write the same memory.
- Its stack is 16 KB in C (`MWCJ_STACK`; the DDE keeps 1 KB of it) and 4 KB in
  BASIC. It can't grow.
- Make an item worth its while: about 50 µs of work or more. Hundreds of
  items is a good number.

If the function crashes on a worker core, `poll` and `wait` return -1 and the
program carries on. On core 0 (without MWC, or helping in `wait`) a crash is an
ordinary error in your program.

`end` waits for the items under way, and kills one that takes over 5 seconds.

## The demo

`RunBASIC` and `RunC` draw the same Mandelbrot set in a window, first with one
worker core and then with all of them, and put both times in the title. Click
in the window for another go. `Test` checks both libraries on this machine and
writes `LogC` and `LogB`, which end in PASS or FAIL.

To build the C demo: run the DDE's `!SetPaths`, then `BuildDDE`.

`MandelC` here was made with the DDE (Norcroft C 5.92).

## Measured, 22 December 2026 (MWC 1.18, 640 x 480, up to 2,000 steps a pixel)

| Seconds | 1 worker core | 3 worker cores | Faster |
|---|---|---|---|
| Pi 4, BASIC demo (assembler) | 1.02 | 0.34 | 3.0x |
| Pi 4, C demo (DDE) | 2.57 | 0.86 | 3.0x |
| Pi 4, C test (GCC) | 1.24 | 0.42 | 3.0x |
| ARMx6, BASIC demo (assembler) | 3.51 | 1.17 | 3.0x |
| ARMx6, C demo (DDE) | 5.37 | 1.79 | 3.0x |
| ARMx6, C test (GCC) | 3.44 | 1.14 | 3.0x |

With core 0 helping as well (`mwcj_wait`, which holds the desktop up), four
cores took a quarter of the time: DDE 2.65 to 0.64 s on the Pi 4, and 5.22 to
1.33 s on the ARMx6. The desktop kept running in every other case.

`Test` passes on both machines, and on RISC OS on Linux with and without MWC.
