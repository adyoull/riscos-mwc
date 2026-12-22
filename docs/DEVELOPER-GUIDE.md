# Using MWC: a guide for developers

MWC lets a RISC OS program run threads on a multicore machine's other
cores, on the stock ROM: the Raspberry Pi 4, i.MX6 Quad, Dual, DualLite and
Solo boards such as the ARMX6 (MWC's A9 build), and RISC OS on Linux. RISC OS itself, the desktop and every task stay on
core 0, as they always have. Only the threads a program sends out run on
cores 1–3.

This guide is for anyone who wants their program to use those cores. It
says how much work that is, how MWC decides where a thread runs, and what a
thread on another core may and may not do.

It covers MWC 1.18 (interface level 16) and UnixLib 5.0.3.13 and later
(5.0.3.15, 22 Dec 2026, is current; riscos-crossdev 1.17 carries it). The
contract itself, every SWI and register, is in [`../INTERFACE.md`](../INTERFACE.md).
How to keep worker threads fast (which SWIs never wait for core 0) is in
[`APP-GUIDE.md`](APP-GUIDE.md).

## How hard is it?

For most programs, not very. If your program already uses POSIX threads,
it's two calls and a relink:

| What you have | What you do | Effort |
|---|---|---|
| A program that uses pthreads (FFmpeg, x264, dav1d, OpenBLAS, a game engine, a compressor) | Relink with UnixLib 5.0.3.13 (crossdev 1.15-mwc4 or later). Call `pthread_mwc_default_np(1)` at the start. Keep any thread that talks to the Wimp or the network at home with one attribute. | An hour. Reel's whole change is about 40 lines |
| The same, with no source change at all | `*Set UnixLib$MWC 1` before running it | None, but every thread goes out, including ones that would be better at home |
| A program that has no threads | Split the work into threads first (a decoder's frames, an image's strips, a level's physics). Then as above | The real work is the splitting, as on any multicore machine |
| DDE C or BBC BASIC, no UnixLib | Use MWCJobs: it runs a function of yours on every core ([its guide](../jobs/MWCJobs/Guide.md)) | A few lines, once the work is split into pieces |
| The same, with threads of your own | Call `MWC_ThreadCreate` and the futex SWIs yourself | A few hundred lines. `test/mwctest*.bas` are working examples |

The same binary runs on a machine without MWC. UnixLib asks for MWC by name
at run time; when it isn't there, every thread runs on core 0 as before. A
program built this way doesn't have to know whether MWC exists.

### The rule: an MWC program must still work on one core

Making a program MWC-compatible must not make it depend on MWC. **It must still
run correctly, single-cored, on a machine where MWC isn't loaded**: on core 0
alone, as it did before. MWC is something a program uses when it's there, not
something it needs.

In practice:
- **Ask at run time.** Check for MWC (`XMWC_Info` with V set, or no
  `MWC$Level`) and fall back when it's missing or below the level you need.
  Never `RMEnsure MWC ... Error` in a !Run file, and never fail at start
  because MWC is absent. UnixLib already does this for pthreads.
- **Every MWC-only feature has a fallback.**
  - The forward word: poll as before if `MWC_SetForwardWord` fails.
  - `MWC_Core0Wait`: a plain wait loop or `OS_UpCall 6`.
  - Thread names, `MWC_CacheOp`, `*MWCInfo`: skip them.
- **Don't assume threads run at the same time.** With MWC absent, threads
  take turns on core 0. A design that only works if two threads truly run
  in parallel (one spins waiting for another without ever yielding) will
  hang there. Use blocking waits (mutexes, condition variables, futexes),
  which work both ways.
- **Keep shared state you change yourself in step.** Anything a program sets
  while using MWC, it puts back in every exit path, MWC or not. Reel's CPU
  speed hold is an example: it uses Portable_Speed2 directly, works with or
  without MWC, and restores on quit, at exit and in its crash handler.
- **Test both ways.** Before release, run the program with MWC loaded and
  after `*RMKill MWC` (quit the program first; MWC refuses while a task that
  used it is running).

The exception is a program that only makes sense on several cores (a
multicore benchmark, a test of MWC itself). It should say so clearly at
start and refuse politely when MWC is missing. That's the exception, not the
rule.

What it has given so far, on a Pi 4 (MWC against core 0 alone):

| Program | Without MWC | With MWC |
|---|---|---|
| `ffmpeg`, AV1 1080p decode (dav1d) | 23 fps | 56 fps |
| `ffmpeg`, VP9 decode | 39 fps | 84 fps |
| `ffmpeg`, H.264 High 10 decode | 19 fps | 47 fps |
| `ffmpeg`, x264 encode | 10 fps | 27 fps |
| Reel, AV1 1080p30 in a window | 14–30 fps, 20 late | 30 fps, 0 late, core 0 75–87% idle |
| OpenBLAS (Octave), dgemm 1024 | 4.7 GFLOP/s | 13.9 GFLOP/s |
| OpenBLAS (Octave), sgemm 1024 | 5.5 GFLOP/s | 20.0 GFLOP/s |
| Strada (WebKit), Octane with its main thread on a worker | 4,431–4,508 | 5,123 |
| MWCJobs demo, DDE C (one worker core, then three) | 2.57 s | 0.86 s |

Every result was checked: the FFmpeg output files' md5s matched, and the
BLAS results were verified independently.

## 1. How it works

![How MWC works](images/mwc-how-it-works.png)

- **MWC is one module.** At start-up it starts cores 1–3 itself (through
  the HAL), gives them a small scheduler, and keeps their code in a block in
  the RMA. Nothing in the ROM changes.
- **A thread on a worker core** runs in user mode, in its own task's
  memory, with its own registers, VFP/NEON state, stack and thread pointer.
  Each worker core has a 1 ms time slice, and a thread prefers the core it
  last ran on.
- **RISC OS isn't re-entrant,** so a worker never runs RISC OS code. When a
  thread calls a SWI, MWC takes it off its core and core 0 runs the SWI for
  it, in that task's turn (see section 5). Mutexes, condition variables,
  thread exit and the clock don't need RISC OS, so they run on the worker
  itself.
- **A fault** (a data abort, an undefined instruction) stops only that
  thread. The core, the task and the machine carry on, and UnixLib turns it
  into a signal on core 0. From level 14 a program can instead have its
  own SIGSEGV/SIGILL handler run on the faulting thread and carry on
  (section 4).
- **When the task ends,** however it ends, MWC stops its threads first.
- **When RISC OS moves a page** a thread may be using (a PMP claim, the GPU
  or VPU taking memory), MWC holds that task's threads for the move, about
  20 µs on a Pi 4, and cleans the page out of every cache first. Other
  tasks' threads carry on (1.08, 1.09).

## 2. Where does a thread run?

UnixLib decides, at `pthread_create`, in the way RISC3D decides where a
program's OpenGL calls go. The program only says what it would like; the
machine decides what it gets.

![Where does a new thread run?](images/mwc-where-threads-run.png)

1. **No MWC** (`XMWC_Info` fails): every thread runs on core 0, time-sliced
   by UnixLib as before. Nothing else is asked.
2. **The thread's attribute says no** (`pthread_attr_setmwc_np(&attr, 0)`):
   it stays on core 0. This always wins.
3. **The program asked** (`pthread_attr_setmwc_np(&attr, 1)` for that thread,
   `pthread_mwc_default_np(1)` for every thread from then on, or
   `UnixLib$MWC=1` read at the first `pthread_create`): it goes to a worker.
4. **Otherwise:** core 0. A program that doesn't ask behaves exactly as it
   did with an older UnixLib.

Also:
- **A thread made by a worker thread** is always on a worker.
- **`sysconf(_SC_NPROCESSORS_ONLN)`** returns the worker cores + 1 with MWC
  (4 on a Pi 4), and 1 without. Use it to size thread pools.
- **At most 255 worker threads** can exist at once, across all tasks
  (level 11; 63 before).

## 3. Using it from a C program

### What you need
- **A Raspberry Pi 4, 400 or CM4, or an i.MX6 board such as the ARMX6,** on
  the stock RISC OS 5.30/5.31 ROM, with MWC loaded: `!Cores.LoadMWC` loads
  the build for the machine (1.16). MWC refuses to load where it can't run. A
  second build of MWC runs under RISC OS on Linux (`rol/`), with the same
  SWIs and version numbers, so the same program can be tested there.
- **UnixLib 5.0.3.13 or later,** through riscos-crossdev 1.15-mwc4 or
  later, so that every header and the library agree. (The release
  candidates from rc9 on also work, but use the release.)
- **An EABI build** (as the crossdev toolchain makes). For the old APCS
  build, `pthread_attr_setmwc_np(&attr, 1)` returns ENOTSUP.
- **Libraries rebuilt with the new headers.** Code compiled against UnixLib
  headers older than rc4 reads a global `errno`, which on a worker is core
  0's, not the thread's. Any library whose code runs on a worker (GLib,
  curl, libxml2 …) must be rebuilt. To find old ones:
  `nm -D --undefined-only lib.so | grep -w errno` (a hit means rebuild).

### Turning it on for the whole program
This is Reel's code, from reelcore. The declarations are weak, so the same
source still links with an older UnixLib, where nothing changes:

```c
#include <pthread.h>
#include <unistd.h>

/* UnixLib 5.0.3.13-rc9 and later; weak, so an older UnixLib still links */
int pthread_mwc_default_np(int on) __attribute__((weak));
int pthread_attr_setmwc_np(pthread_attr_t *attr, int on) __attribute__((weak));

/* Call once, early in main (before making threads). Returns the cores to use. */
int use_worker_cores(void)
{
    long n;
    if (getenv("MyApp$NoMWC"))                 /* a switch for testing */
        return 1;
    if (!pthread_mwc_default_np || pthread_mwc_default_np(1) != 0)
        return 1;                              /* no MWC: everything on core 0 */
    n = sysconf(_SC_NPROCESSORS_ONLN);         /* workers + 1 with MWC, else 1 */
    return n > 1 ? (int)n : 1;
}
```

Then size your thread pool from the result. FFmpeg's decoders take one
thread a core (dav1d is quickest with 3).

### Keeping a thread at home
Some threads are better on core 0: see section 4. Give them an attribute:

```c
static int create_home_thread(pthread_t *th, void *(*fn)(void *), void *arg)
{
    pthread_attr_t attr;
    int r;
    if (!pthread_attr_setmwc_np || pthread_attr_init(&attr) != 0)
        return pthread_create(th, NULL, fn, arg);
    pthread_attr_setmwc_np(&attr, 0);          /* stay on core 0 */
    r = pthread_create(th, &attr, fn, arg);
    pthread_attr_destroy(&attr);
    return r;
}
```

### Sending out only some threads
If the program's default stays off, ask per thread instead, with
`pthread_attr_setmwc_np(&attr, 1)`. Strada does this by thread name:
WebKit's JIT and heap helpers and Skia's CPU workers go out, while its
network, compositor and IPC threads stay home.

### Naming threads
`pthread_setname_np(thread, "decoder 2")` also names a worker thread in MWC,
so !Cores and `*MWCInfo` show it (15 characters at most).

### Priority
With UnixLib 5.0.3.15 and MWC 1.17 or later, `pthread_setschedparam` sets a
worker thread's priority, from -16 to 15 with 0 normal. Higher runs first.
`SCHED_FIFO` and `SCHED_RR` become +4 or +8, and `nice` on a worker thread
becomes -4 or -8. From 1.18 a higher-priority thread starts at once, even with
every worker busy. See [`APP-GUIDE.md`](APP-GUIDE.md) for when it helps.

### Without changing the program
`*Set UnixLib$MWC 1` before starting a program built with UnixLib 5.0.3.13
sends every thread it makes to the workers. It's a quick way to try a
program. It's worth changing the source afterwards, because a network or
sound thread is usually better at home.

## 4. What a thread on a worker core may do

| Do | Don't |
|---|---|
| Compute: decode, convert, compress, filter, simulate, JIT-compile | Call the Wimp (`Wimp_Poll`, `Wimp_StartTask`, `Wimp_CloseDown`, `Wimp_ReportError`). Even `Wimp_SendMessage` isn't guaranteed. Hand Wimp work to a core-0 thread |
| Use mutexes, condition variables, semaphores, `pthread_join`, `usleep`, `clock_gettime`: no trip to core 0 | Make SWIs nonstop (a socket reader, tiny `read`s in a loop). Each one runs on core 0 (section 5); keep such threads home |
| Read and write files in big blocks, and `malloc` | Use memory that isn't mapped yet: lazily mapped areas fault (UnixLib commits thread stacks for you) |
| JIT-compile and run the code: `OS_SynchroniseCodeAreas` with a range is done on the worker itself, by address | Sync the whole cache when a range will do: it's broadcast to every core |
| Read the clock directly (`clock_gettime`, CNTVCT in user mode), on workers and, from level 12, on core 0 | Poll a SWI clock in a tight loop |
| Call SWIs in their X form; check V | Call a SWI from Thumb code (it faults the thread). Make SWIs from ARM code |
| Use VFP and NEON freely | Depend on running beside a particular core-0 thread at the same instant |

A thread that breaks a rule usually just stops with a fault. The machine
carries on, and `*MWCInfo` shows where (section 8).

**Handling faults yourself (level 14):** with `*Set UnixLib$MWCFaults 1`
(or UnixLib's call for it), a fault on a worker thread runs the program's
own SIGSEGV/SIGILL/SIGBUS handler on that thread, and the handler can return
and carry on. Java's null checks and stack banging rely on this. Without
it, the faulting thread ends and the fault is reported on core 0, as
before. Underneath are `MWC_SetFaultEntry` and `MWC_ResumeContext`.

## 5. A SWI from a worker thread

![A SWI from a worker thread](images/mwc-forwarded-swi.png)

- **The thread waits off its core** (state 6) while the SWI is forwarded.
  Its core runs another thread meanwhile.
- **Core 0 runs it in the task's turn,** with the task paged in, from a
  callback: the doorbell asks for one, and so does the Wimp's post-filter
  when the task gets control. So the SWI sees the right application space.
- **Some SWIs don't wait for the task's turn (level 13):** those that need
  no Wimp context and pass no pointer into application space are served
  in whatever task's turn comes first. That covers the clock and system
  variable reads, territory calls, UnixLib's dynamic-area calls and, since
  0.46, file reads and writes on local discs (SDFS, ADFS, SCSI, RAM, HostFS,
  FAT32, DOSFS). The full list is in [`APP-GUIDE.md`](APP-GUIDE.md).
- **The cost:** about 3 µs of core 0 for each SWI, against a fraction of a
  microsecond for a direct call. A few thousand a second don't matter.
- **The budget (level 8):** core 0 spends at most 40% of each 10 ms serving
  forwarded SWIs. The rest is kept for the program's own core-0 code and the
  rest of the desktop. Beyond that, a stream of SWIs waits for the next
  tick, at about 60,000 trivial SWIs a second. So batch I/O: one 64 KB read
  costs the same as a 1-byte one.
- **SWIs that never leave the worker:** `MWC_FutexWait`, `MWC_FutexWake`,
  `MWC_Yield`, `MWC_ThreadExit`, `MWC_CacheOp`, `MWC_CurrentCore`,
  `MWC_ReadCounter`, `MWC_ResumeContext`, `OS_SynchroniseCodeAreas` (a range)
  and `OS_ReadMonotonicTime` (1.07). UnixLib's mutexes, condition variables,
  joins and sleeps are built on these, and its clock reads the core's
  counter directly (on the A9 build MWC answers that read itself).
- **Refused:** `Wimp_Poll` and `Wimp_PollIdle` from a worker return an
  error (&82441B). Poll from a core-0 thread.

## 6. Wimp programs whose main work is on workers

A desktop program's Wimp task polls on core 0, so its worker threads' SWIs
are served only in its turn. If the program spends most of its time in
`Wimp_Poll`, give it a **forward word** (level 7). MWC sets the word
whenever one of its threads forwards a SWI, so the Wimp gives the task its
turn straight away:

1. Claim a word in the RMA (it must be outside application space).
2. `MWC_SetForwardWord <address>`.
3. Pass it to `Wimp_Poll` as the poll word (mask bit 22; bit 23 for
   priority). Clear it after each return.
4. `MWC_SetForwardWord 0` before freeing it, and on every exit path.

Strada's experimental "stage 2" (WebKit's main thread on a worker, with a
core-0 pump) works this way. Most programs don't need it: Reel polls often
enough without it.

## 7. Without UnixLib: MWCJobs, or the SWIs directly

For heavy calculation in a native program (DDE C, GCC or BBC BASIC), start
with **MWCJobs** ([its developer guide](../jobs/MWCJobs/Guide.md)). You
give it a function and a number of items, it runs them on every worker core,
and it can set a Wimp poll word at the end. Without MWC it does the work on
core 0. Its demo draws the Mandelbrot set 3.0 times as fast on three worker
cores as on one, on both the Pi 4 and the ARMX6. The guide has tested examples
of floating point (VFP), locks and SWIs in a job.

![MWCJobs](../jobs/MWCJobs/images/mwcjobs-how-it-works.png)

To do it yourself:

From BASIC or assembler, a thread is a function that MWC runs on a worker:

1. `XMWC_Info`: if V is set, there's no MWC. r1 is the number of worker
   cores, and r8 the interface level (16). An Obey file or BASIC program
   can also read `MWC$Version` (`1.18`), `MWC$Level` and `MWC$Cores`,
   which MWC sets while it is loaded.
2. Claim and map the thread's stack on core 0 (a `DIM` in BASIC is fine).
3. `MWC_ThreadCreate` with r0 = entry, r1 = its argument, r2 = the top of
   its stack (8-byte aligned), r3 = 0, r4 = a thread pointer. You get a
   handle back. The thread starts at once.
4. Share data through memory. Sleep and wake with `MWC_FutexWait` and
   `MWC_FutexWake` on a word.
5. Optionally, `MWC_SetPriority` with r0 = the handle and r1 = -16 to 15
   (level 16): higher runs first, 0 is normal, and threads don't inherit
   it.
6. `MWC_ThreadInfo` gives its state (3 finished, 4 killed, 5 faulted).
   Then `MWC_ThreadFree`.
7. `MWC_TaskExit` before the program ends (MWC does it anyway if you
   forget).

`test/mwctest4.bas`, `mwctest5.bas` and `mwctest8.bas` each build threads
in BASIC's assembler and run them. They make good starting points. Every
SWI, flag and error is in [`INTERFACE.md`](../INTERFACE.md).

## 8. Checking it works

- **`*MWCInfo`** lists the worker cores, threads made, finished, killed and
  faulted, and SWIs forwarded and served.
  - **The last 3 thread faults** are kept after their tasks end: pc,
    address, lr and sp.
  - **"core 0:"** shows which task has core 0, and for how long since its
    `Wimp_Poll`. If one task keeps it for over a second, the pcs where it
    is are sampled (user or SVC mode). This tells you at once if a program
    has stopped polling.
  - **"serving paused at the limit N"** counts when a SWI stream hit the
    budget.
  - **"page moves"** counts the OS's page moves, how many held only the
    tasks concerned, and how long threads were held (1.09).
  - **"waits for core 0"** gives how long forwarded SWIs waited, and the
    table below it lists the most costly SWIs, each with its longest wait
    and the pc and lr that called it. That points at the code to batch or
    move home. `*MWCInfo reset` starts the counts again.
- **!Cores** shows each core's load, and each thread by name, with its task,
  core and priority (0.6: Menu on a thread to change it). Click a task in
  the Tasks tab for its details.

  ![!Cores, Threads](../jobs/MWCJobs/images/cores-threads-mwcjobs.png)

- **Your own switch** (`MyApp$NoMWC`) lets you compare with and without on
  the same build. Reel's log prints "N threads (MWC)" when its decoder runs
  on the workers.
- **Updating MWC:** quit every program that has used it first. `*RMKill MWC`
  and an `*RMLoad` over it are refused ("MWC is in use") while one is
  running. Then load the new build (run the new `!Cores.LoadMWC`, or
  `*RMLoad` the module for the machine): the worker cores move to it with no
  restart. If the load is refused with "The worker cores run a different
  MWC", MWC still counts a thread from a killed program: load the running
  build again to clear the count, then the new one.
- **A stuck thread:** `*MWCKill <handle>` (from `*MWCInfo`) or
  `*MWCKill all`.
- **Testing in a TaskWindow:** start the TaskWindow from an Obey file
  (double-click it, or `Filer_Run`), not with `*TaskWindow` typed from a
  context that has another task paged in: that ends the other task.

## 9. Limits and status

- **Machines:** the Raspberry Pi 4 (`MWC`), i.MX6 Quad, Dual, DualLite and
  Solo boards (`MWC-A9`; on the ARMX6 the clock is capped while MWC threads live: 948 MHz on the
  test machine, set with `MWC$ClockCap`, or 852 if that isn't set, because its supply can't hold four busy cores
  at 1020 MHz: see [the README](../README.md#the-armx6s-clock-cap)) and
  RISC OS on Linux. Other multicore boards, other Cortex-A9 boards included,
  need their own platform layer; MWC refuses to load on them (1.16).
- **Numbers:** ROOL allocated the SWI chunk &5B140 and the error block
  &824400 on 17 Dec 2026 (builds up to 100 used the placeholders &5E700 and
  &81A500). Use SWI names, or `MWC_Info` r7 plus the offset, so a program
  doesn't depend on either.
- **UnixLib:** 5.0.3.13 (11 Dec 2026) was the first release with MWC
  support; 5.0.3.15 (22 Dec 2026) is current and adds thread priorities.
- **255 worker threads** at once, system-wide.
- **Loading:** `!Cores` in Utilities carries all three builds in
  `!Cores.Modules`, and `!Cores.LoadMWC` loads the one for the machine.
  Load it from your boot sequence with MWC's `PreDesk-MWC` file
  (`Run <Boot$Dir>.^.Utilities.!Cores.LoadMWC`). The !Cores application
  shows each core's load and every worker thread.
- **What changed in each version:** [`../CHANGELOG.md`](../CHANGELOG.md).

---
Copyright (c) 2026 Andrew Youll. MIT licence (see [LICENSE](../LICENSE)).
