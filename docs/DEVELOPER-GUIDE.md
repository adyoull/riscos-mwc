# The MWC developer guide

Copyright (c) 2026 Andrew Youll. MIT licence (see [LICENSE](../LICENSE)).

How to make a RISC OS program use a multicore machine's other cores with MWC
(MultiWorkerCores). For MWC 1.35, interface level 17.

> ## Only one multicore module at a time
>
> **Never run MWC at the same time as another module that uses the
> processor's other cores.** Two modules can't share them. The hardware won't
> work properly, and RISC OS will crash.
>
> - **Have one or the other in your boot sequence,** not both.
> - **Restart the machine to change over.** `*RMKill` isn't enough: the cores
>   have already been started, and stay in the first module's hands.
> - **MWC is the only one your programs need.** Any number of programs can use
>   it at once.
>
> [Section 2](#2-one-module-runs-the-cores) says why, and what to tell your
> users.

**Contents**

1. [What MWC does](#1-what-mwc-does)
2. [One module runs the cores](#2-one-module-runs-the-cores)
3. [Which way in?](#3-which-way-in)
4. [Your program must still work without MWC](#4-your-program-must-still-work-without-mwc)
5. [Is MWC there?](#5-is-mwc-there)
6. [C and C++ with pthreads](#6-c-and-c-with-pthreads)
7. [DDE C and BBC BASIC: MWCJobs](#7-dde-c-and-bbc-basic-mwcjobs)
8. [The SWIs directly](#8-the-swis-directly)
9. [What a worker thread may do](#9-what-a-worker-thread-may-do)
10. [SWIs from a worker thread](#10-swis-from-a-worker-thread)
11. [Desktop programs](#11-desktop-programs)
12. [Memory, caches and generated code](#12-memory-caches-and-generated-code)
13. [Faults](#13-faults)
14. [Getting the speed](#14-getting-the-speed)
15. [Differences between machines](#15-differences-between-machines)
16. [Testing and finding problems](#16-testing-and-finding-problems)
17. [Before you release](#17-before-you-release)
18. [Reference](#18-reference)

## 1. What MWC does

RISC OS uses one core of the processor. MWC is a module that starts the
others, on the stock ROM, and runs programs' threads on them.

![How MWC works](images/mwc-how-it-works.png)

| Word | Meaning here |
|---|---|
| **Core 0** | The core RISC OS, the desktop and every task run on, as always |
| **Worker core** | One of the others: cores 1 to 3 on a four-core machine |
| **Worker thread** | A thread a program has sent to the worker cores |
| **Forwarded SWI** | A SWI a worker thread makes that core 0 runs for it |

- **A worker thread runs in user mode,** in its own task's memory, with its
  own registers, VFP and NEON state, stack and thread pointer.
- **Worker threads are pre-emptive, with priorities.** RISC OS and the desktop
  stay co-operative on core 0, so your main thread still has to call
  `Wimp_Poll`.
- **Each worker core gives a thread 1 ms at a time,** then looks for another.
  A thread goes back to the core it last used when it can.
- **RISC OS isn't built to run on two cores at once,** so its code never runs
  on a worker. MWC passes a worker thread's SWIs to core 0, apart from the few
  it can answer itself (section 10).
- **Nothing moves by itself.** A thread stays a worker thread, or stays on
  core 0, for its whole life. A program that doesn't ask for MWC runs exactly
  as it did.
- **When a program ends,** however it ends, MWC stops its threads first.

What it gains is in [the README's benchmarks](../README.md#benchmarks): up to
3.0 times the speed on three worker cores, for work that splits well.

## 2. One module runs the cores

![Only one module can run the cores](images/mwc-one-module.png)

**A core can only have one owner.** To use a core, a module starts it through
the HAL and gives it code, page tables and interrupts of its own. The HAL can
do that once for each core. Starting a core that is already running has no
defined result.

If a second multicore module does this while MWC is running, both think they
own the same cores, timers and interrupts. Threads run the wrong code or none,
memory is changed under them, and RISC OS crashes. The same goes for loading
MWC while another such module is running. The SMP module is one example, but
it applies to any module that starts the other cores, including an experiment
of your own.

### Programs belong to one module or the other
**A program written for one multicore module can't use another's cores.** Each
module has its own SWIs and its own rules for threads.

| The program | With MWC loaded | With another multicore module instead | With neither |
|---|---|---|---|
| Written for MWC | Uses the other cores | Runs on core 0 | Runs on core 0 |
| Written for another module | Gets no cores from MWC. Whether it runs at all is up to that program | Uses the other cores | Up to that program |
| Ordinary, one core | Runs as always | Up to that module | Runs as always |

- **The top row holds for programs that follow section 4.** One that insists on
  MWC won't start without it.
- **Don't load the other module to make its programs work** while MWC is
  loaded. Change over, and restart.
- **To support both,** a program needs code for each. Ask which module is
  loaded, use that one, and never load either.

### What users should do
- Keep **one** multicore module in `!Boot.Choices.Boot.PreDesk`.
- To change to another: take the old one out, put the new one in, and restart.
  On an ARMX6, switch it off and on.

### What developers should do
- **Don't start the cores yourself.** If your program or module needs them,
  use MWC's threads. Don't call `HAL_SMPStartup`.
- **Don't put a multicore module of your own in your application,** or load
  one from `!Run`.
- **Don't put a copy of MWC in your application either.** Another copy may be
  a different version from the one that's running. Ask users to install
  MWC, which has the right build for each machine. **Don't look for the module
  by its file name:** it's in `!Boot.Resources.!Cores` now and was in
  `Utilities.!Cores` before. Ask `MWC_Info` whether MWC is there.
- **Say so in your `!Help`.** For example:

  > This program goes faster with MWC, which runs it on the processor's other
  > cores. Don't load any other multicore module at the same time: the machine
  > will crash.

### What is fine
- **Several programs using MWC at once.** They share the worker cores, up to
  255 worker threads in all.
- **Programs that don't use MWC,** running beside those that do.
- **Ordinary modules,** which run on core 0. Drivers for the GPU, video or
  sound aren't multicore modules.
- **PThreadTicker,** which UnixLib uses for threads on core 0.

## 3. Which way in?

| What you have | What you use | Effort |
|---|---|---|
| A C or C++ program that already uses pthreads | UnixLib: one call at the start, and a relink (section 6) | An hour or so |
| The same, just to try it | `*Set UnixLib$MWC 1` before running it | None |
| DDE C or BBC BASIC, or GCC with no threads | MWCJobs: it runs a function of yours for each item of a job (section 7) | A few lines, once the work is in pieces |
| Assembler, a JIT, a language's own threads | MWC's SWIs (section 8) | A few hundred lines |

**The real work is splitting the job.** MWC runs threads side by side; it
can't divide a single one. Look for:
- the rows or tiles of a picture, the frames of a video, the blocks of a file;
- many objects treated the same way, such as thumbnails or paths to find;
- one long calculation that could run beside the user interface.

Work that has to go in order, or that mostly waits for a disc or the network,
gains little.

## 4. Your program must still work without MWC

**An MWC program must run correctly on a machine where MWC isn't loaded,** on
core 0 alone. MWC is something it uses when it's there.

- **Ask at run time,** and carry on if the answer is no. Never use
  `RMEnsure MWC ... Error` in a `!Run` file.
- **Give every MWC feature a fallback:**

  | If this isn't there | Do this instead |
  |---|---|
  | The forward word (section 11) | Poll as before |
  | `MWC_Core0Wait` | Poll, or wait with `OS_UpCall 6` |
  | Priorities, thread names, `MWC_CacheOp` | Leave them out |

- **Don't assume that threads run at the same moment.** Without MWC they take
  turns. A thread that spins, waiting for another without giving way, hangs.
  Mutexes, condition variables and futexes work both ways.
- **Test both ways** before each release (section 16).

UnixLib and MWCJobs follow this rule for you.

## 5. Is MWC there?

| From | Ask |
|---|---|
| Obey, `!Run`, BASIC | `MWC$Level` is set while MWC is loaded. So are `MWC$Version` (`1.35`) and `MWC$Cores` (worker cores + 1) |
| C with UnixLib | `sysconf (_SC_NPROCESSORS_ONLN)`, after asking for MWC: 1 means no |
| C or BASIC with MWCJobs | `mwcj_cores ()` or `FNmwcj_cores`: 0 means no |
| SWIs | `XOS_SWINumberFromString` for `MWC_Info`; if V is clear, call it |

`MWC_Info` gives the number of worker cores in r1 and the **interface level**
in r8. Later levels only add things, so check that the level is at least the
one you need, never that it equals it.

    If "<MWC$Level>" = "" Then Echo MWC isn't loaded Else Echo MWC has <MWC$Cores> cores

## 6. C and C++ with pthreads

### What you need
- **UnixLib 5.0.3.19 or later** if you can, from
  [its releases](https://github.com/adyoull/riscos-unixlib/releases). Before it,
  `pthread_join` could wait for ever for a thread that ended without
  `pthread_exit`. Before 5.0.3.18, a thread that crashed as it started could go
  unreported. Before 5.0.3.17,
  `pthread_join` could wait for ever, a worker reading files without a pause
  could keep the main thread waiting, and `poll` and `select` on a worker could
  come back about 20 ms late. **Link your program
  again** to get them; a newer MWC doesn't change what's in your program.
- **5.0.3.16,** in riscos-crossdev 1.18, is the oldest to use. MWC support
  began in 5.0.3.13, but with 5.0.3.15 a program that carries on after a
  SIGSEGV or SIGILL handler can crash.
- **An EABI build,** which crossdev makes.
- **Every library built with those headers too.** Code built with UnixLib
  headers from before 5.0.3.13-rc4 uses one `errno` for all threads, which is
  wrong on a worker. To find a shared library that needs rebuilding:
  `nm -D --undefined-only lib.so | grep -w errno`.

### A complete program
[`examples/primes.c`](examples/primes.c) counts the primes below 3,000,000 on
every worker core, and on core 0 without MWC. The parts that matter:

```c
/* weak, so that an older UnixLib still links */
extern int pthread_mwc_default_np (int on) __attribute__ ((weak));

static int cores (void)
{
  long n;
  if (getenv ("Primes$NoMWC") || !pthread_mwc_default_np || pthread_mwc_default_np (1))
    return 1;                                   /* every thread on core 0 */
  n = sysconf (_SC_NPROCESSORS_ONLN);           /* ask after the call above */
  return n > 1 ? (int) n - 1 : 1;               /* one thread for each worker core */
}

static void *worker (void *arg)
{
  int first, i, found;
  for (;;)
    {
      pthread_mutex_lock (&lock);               /* take the next piece */
      first = next_piece; next_piece += PIECE;
      pthread_mutex_unlock (&lock);
      if (first >= LIMIT) return NULL;
      for (found = 0, i = first; i < first + PIECE && i < LIMIT; i++)
        found += is_prime (i);                  /* the work: no lock, no SWIs */
      pthread_mutex_lock (&lock);
      total += found;
      pthread_mutex_unlock (&lock);
    }
}
```

`main` makes the threads with `pthread_create` and joins them, as on any
system. If it can't make any, it calls `worker` itself.

- **Call `pthread_mwc_default_np (1)` before making threads,** and before
  `sysconf`: UnixLib counts the worker cores only once the program has asked.
- **How many threads?** One for each worker core if the main thread only waits
  or polls. One more if it works as well.
- **Small pieces, taken as needed,** keep every core busy to the end, even
  when some pieces take longer.

### Where does a thread run?

![Where does a new thread run?](images/mwc-where-threads-run.png)

UnixLib decides at `pthread_create`, in this order:

1. **MWC isn't loaded:** core 0.
2. **The thread's attribute says no:** core 0.
3. **The attribute says yes, or the program asked for all its threads,** with
   `pthread_mwc_default_np (1)` or `UnixLib$MWC` set to 1: a worker.
4. **Otherwise:** core 0.

A thread made by a worker thread is always a worker thread. The main thread is
always on core 0.

### Keeping a thread on core 0
Do this for a thread that calls the Wimp, or that makes SWIs all the time,
such as one reading a socket:

```c
int pthread_attr_setmwc_np (pthread_attr_t *attr, int on) __attribute__ ((weak));

static int create_on_core0 (pthread_t *th, void *(*fn) (void *), void *arg)
{
  pthread_attr_t attr;
  int r;
  if (!pthread_attr_setmwc_np || pthread_attr_init (&attr) != 0)
    return pthread_create (th, NULL, fn, arg);
  pthread_attr_setmwc_np (&attr, 0);
  r = pthread_create (th, &attr, fn, arg);
  pthread_attr_destroy (&attr);
  return r;
}
```

To send out only a few threads, leave the program's default alone and use
`pthread_attr_setmwc_np (&attr, 1)` for those.

### Names
`pthread_setname_np (thread, "decoder 2")` gives a thread a name, which !Cores
and `*MWCInfo` show. Up to 15 characters.

### Priority
`pthread_setschedparam` sets a worker thread's priority, from -16 to 15, with
0 normal. It needs MWC 1.17 or later.

| You ask for | The worker thread gets |
|---|---|
| `SCHED_OTHER`, -16 to 15 | That |
| `SCHED_FIFO` or `SCHED_RR`, 1 to 49 | +4 |
| `SCHED_FIFO` or `SCHED_RR`, 50 to 99 | +8 |
| `nice` 1 to 10, from the thread | -4 |
| `nice` 11 to 19, from the thread | -8 |

- **The highest ready thread runs first.** It takes a core from a lower one
  at once (1.18).
- **Nothing starves:** a thread passed over 16 times gets a turn.
- **Threads on core 0 aren't affected.** They share it as before.

Raise the thread that the user would notice, such as sound. Lower background
work, such as indexing.

### Without changing the program
`*Set UnixLib$MWC 1` sends every thread of programs started after it to the
workers. It's a quick trial. A finished program should choose for itself,
because some threads are better on core 0.

## 7. DDE C and BBC BASIC: MWCJobs

MWCJobs is a small library for programs that don't use UnixLib. You give it a
function and a number of items. It calls the function once for each item, on
every worker core, and does the work on core 0 when there's no MWC.

![How a job runs](../jobs/MWCJobs/images/mwcjobs-how-it-works.png)

```c
#include "mwcjobs.h"

static void row (void *arg, int y) { /* work out row y */ }

job = mwcj_start (row, &picture, height, 0);    /* returns at once */

/* on null events */
if ((left = mwcj_poll (job, 5)) <= 0)
  { mwcj_end (job); /* 0: finished, -1: it crashed */ }
```

```
PROCmwcj_start(row%,params%,height%,0)
REM on null events:
IF FNmwcj_poll(5)<=0 THEN PROCmwcj_end
```

- **The DDE** links with `MWCJobs:o.MWCJobsLib`. GCC programs add
  `c.mwcjobs`. BASIC uses `LIBRARY`.
- **In BASIC,** the routine that runs on the workers is in BASIC's assembler.
- **DDE C's `float` and `double` don't work on a worker.** They use FPA
  instructions, which RISC OS emulates on core 0 only. **Build the program with
  [MWCCLib](https://github.com/adyoull/riscos-mwcclib) and they do**
  ([how](../jobs/MWCJobs/Guide.md#dde-c-with-mwcclib)). Stuart Swales'
  apcs_softpcs library, whole numbers and VFP from ObjAsm work too.

[The MWCJobs guide](../jobs/MWCJobs/Guide.md) covers floating point, locks,
SWIs and errors, with a tested example of each.

## 8. The SWIs directly

### A complete program
[`examples/Threads.bas`](examples/Threads.bas) runs a routine on three worker
threads from BBC BASIC, and on core 0 without MWC. In outline:

```
SYS "XOS_SWINumberFromString",,"MWC_Info" TO n%;f%
IF f% AND 1 THEN PRINT "No MWC: core 0 does the work"

SYS "MWC_ThreadCreate",work%,block%,stacktop%,0,0 TO thread%

REPEAT                                       : REM or on null events
  SYS "MWC_ThreadInfo",thread% TO state%
UNTIL state%>=3 AND state%<=5                : REM 3 finished, 4 killed, 5 faulted

SYS "MWC_ThreadFree",thread%
SYS "XMWC_TaskExit"
```

The routine gets `block%` in R0. When it returns, the thread ends, and what it
left in R0 is its result.

### A thread's life

| Step | SWI | Notes |
|---|---|---|
| 1. Make its stack | | Memory that is already there: a `DIM` or `malloc`. The top must be 8-byte aligned |
| 2. Start it | `MWC_ThreadCreate` | r0 entry, r1 its argument, r2 the top of its stack, r3 0, r4 its thread pointer. Gives a handle |
| 3. Name it, set its priority | `MWC_SetThreadName`, `MWC_SetPriority` | Both optional |
| 4. Let it work | | It shares your memory |
| 5. See it end | `MWC_ThreadInfo` | Only states **3, 4 and 5** mean ended. 6, 7 and 8 are still alive |
| 6. Free it | `MWC_ThreadFree` | Then its stack can be used again |
| 7. Before the program ends | `MWC_TaskExit` | MWC does this if you don't, but do it before you free or reuse the threads' memory |

**Your error handler must stop the threads** before the language takes its
memory back. The example's `PROCtidy` does.

### Waiting and waking
A **futex** is any aligned word in your memory that threads sleep on.

- **`MWC_FutexWait`** (r0 the word's address, r1 the value you expect, r2 and
  r3 a deadline or 0): the thread sleeps if the word still has that value.
- **`MWC_FutexWake`** (r0 the address, r1 how many): wakes sleepers. **Change
  the word first,** then wake.
- **Always look at your condition again** after a wait. A wake can come early.
- **On core 0 `MWC_FutexWait` doesn't sleep.** It returns 2 at once. There,
  poll, or use `MWC_Core0Wait`, which sleeps until a wake or the next
  interrupt.

**Two programs, or two copies of one,** can sleep at the same address, because
each has its own memory from &8000 up. From 1.24 a wake there reaches only your
own program's threads. Before, it could go to the other's.

These run on the worker without core 0, so they're cheap. To build a lock on
them, use LDREX and STREX with a DMB, and call the SWIs only when a thread has
to wait. `jobs/make/mwcjobs.s` has a tested one.

### Calling the SWIs
- **Use names,** or the chunk number `MWC_Info` returns in r7 plus the offset.
- **On a worker use the X form,** and look at V.
- **Call SWIs from ARM code.** A SWI from Thumb code faults the thread.
- **Registers** that a SWI doesn't return are kept.

[`INTERFACE.md`](../INTERFACE.md) has every register, flag and error.
`test/mwctest*.bas` and `tests/a9/` have more working code.

### From a module

A thread always belongs to a task, so a module can't make its own. It can use
the ones its front end makes:

- The front end makes the threads. They sleep in `MWC_FutexWait` on a word in
  a dynamic area or the RMA (anywhere from &20000000 up).
- The module puts a job in that area, does a `DMB`, changes the word and calls
  `MWC_FutexWake`. It wakes the threads whichever task is paged in, from a
  callback too.
- A thread may run code in the RMA. It makes no SWIs in the job, and never
  touches another program's slot.
- **Without MWC, or if the front end goes, the module does the job itself.** So
  core 0 takes jobs from the same list, and waits only for ones a thread has
  begun.
- Don't shrink or free memory a job is using, and refuse `*RMKill` while a
  thread can be in the module's code.

RDPServer compresses its screen this way: 59 ms on core 0 alone on a Pi 4, and
21 on four cores.

## 9. What a worker thread may do

| Do | Don't |
|---|---|
| Calculate: decode, compress, filter, simulate, compile | Call the Wimp or draw. Pass that to core 0 |
| Use VFP and NEON | Use DDE C's `float` and `double`, unless built with MWCCLib or apcs_softpcs |
| Use mutexes, condition variables, semaphores, sleeps and clocks | Spin while waiting for core 0 |
| Read and write files in big blocks | Make small SWIs in a tight loop |
| `malloc` and `free` (UnixLib) | Call the DDE C library: it isn't made for two cores at once |
| Generate and run code | Call `OS_Exit` (MWC refuses it from 1.19), `OS_EnterOS`, or a SWI that calls your program back |

**Two threads can now really run at once.** Bugs that never showed on one core
will. Anything two threads share, and at least one changes, needs a lock or an
atomic operation. That includes "it's only a counter".

## 10. SWIs from a worker thread

![A SWI from a worker thread](images/mwc-forwarded-swi.png)

A forwarded SWI takes the thread off its core. Core 0 runs the SWI, then the
thread carries on. Its core runs another thread meanwhile.

| Kind | Which | Cost |
|---|---|---|
| **Answered on the worker** | MWC's futexes, Yield, ThreadExit, CacheOp, CurrentCore, ReadCounter and ResumeContext; `OS_ReadMonotonicTime`; `OS_SynchroniseCodeAreas` for a range | Small |
| **Run in any task's turn** | Those that need no Wimp context: reading system variables, territory calls, dynamic area calls, and reading and writing open files on local discs. Only if no register points below &20000000 | About 3 µs of core 0, and a short wait |
| **Run in your task's turn** | Everything else | The same, and a wait that can be many milliseconds when other tasks are busy |
| **Refused** | `Wimp_Poll`, `Wimp_PollIdle`, `MWC_Core0Wait` | |

- **Use fewer, bigger calls.** Reading 64 KB takes one SWI, just as one byte
  does.
- **Keep buffers above &20000000** if you can. UnixLib's heap, `mmap` memory
  and thread stacks already are.
- **There's a limit.** Core 0 gives at most about 40% of its time to these
  SWIs, so that the desktop stays quick. That's about 60,000 trivial SWIs a
  second. When every task is idle, they get more (1.19).

### Reading files
Core 0 does the reading either way, so other cores don't make a disc faster.
What they can do is the work that follows: unpacking, decoding, checking.

**The fastest pattern measured:** the main thread reads a big block at each
`Wimp_Poll`, and hands it to the workers. Reading a file and working out its
SHA-256:

| | Pi 4 (SD card) | ARMX6 (SSD) |
|---|---|---|
| Read and hash on core 0, 64 KB at a time | 15.2 MB/s | 13.6 MB/s |
| Core 0 reads 64 KB, one worker hashes | 19.7 MB/s | 17.9 MB/s |
| Core 0 reads 256 KB, three workers hash | Not run: the card gives 22 MB/s | **44.2 MB/s** |
| A worker reads 64 KB, one worker hashes (1.18) | 12.5 MB/s | 18.2 MB/s |

- **Size:** 64 KB a poll suits an SD card, and 256 KB an SSD. The desktop
  waits while each block is read: 26 ms for 256 KB from the Pi's card.
- **Reading on a worker is simpler,** and fine when speed isn't the point.
  With 1.19 it no longer stops the desktop, whatever the size. While the
  program only polls, 64 KB reads went from 12.5 to 18.1 MB/s on the Pi 4,
  and from 18.6 to 34.9 on the ARMX6. If it's busy, or sleeps in
  `Wimp_PollIdle`, they're no faster than before.
- **Without MWC** the same program must read and work on core 0, a block at a
  time.

## 11. Desktop programs

**The usual pattern** keeps the desktop on core 0 and sends out the work:

1. The main thread calls `Wimp_Poll`, draws, and answers the user.
2. Worker threads calculate into memory of their own.
3. On null events, the main thread looks for finished work and shows it.

Don't wait for a worker on the main thread. `pthread_join` or `mwcj_wait` in
the middle of a Wimp program holds up the whole desktop.

**For a short job that the user is waiting for** (a few ms), three things
decide whether a worker helps. Strada measured them with its secure
connections: 36 ms from handing over to picking up without them, 5 ms with
all three.

1. **The worker sets a flag in memory when it finishes.** It doesn't tell core 0
   with a SWI, such as a write to a pipe. That can wait for your task's next
   turn, which was 20 to 40 ms away.
2. **Core 0 waits for it briefly instead of calling `Wimp_Poll`,** which gives
   the turn away. Set a limit, such as 20 ms, and wait with `sched_yield`, so
   that your threads' SWIs are still run. The desktop stops meanwhile, so keep
   this for jobs you know are short.
3. **Use the result before the next `Wimp_Poll`.**

**To be woken instead of polling,** use a poll word: a word in the RMA, passed
to `Wimp_Poll` in r3 with mask bit 22 set. MWCJobs has one ready
(`mwcj_pollword`).

**If your worker threads make many SWIs,** use the forward word. MWC sets it
whenever one of your threads needs core 0, so the Wimp gives your task its
turn soon:

1. Claim a word in the RMA, and set it to 0.
2. `MWC_SetForwardWord` with its address.
3. Pass it to `Wimp_Poll` as the poll word (mask bit 22). Set it to 0 after
   each return.
4. `MWC_SetForwardWord` with 0 before you free it, on every way out.

**Before `system`, `vfork` or starting another program in your place,** UnixLib
parks the threads for you. With the SWIs, use `MWC_Park` and `MWC_Resume`.

## 12. Memory, caches and generated code

- **Everything a thread touches must be mapped.** Commit stacks and lazily
  mapped areas on core 0 first. UnixLib does this for its thread stacks.
- **Growing the slot** while threads run is fine: MWC sees it. From 1.22 it's
  cheap too. Before, each growth made MWC touch the whole slot.
- **Don't shrink the slot, or free memory,** that a thread may still use.
  Shrinking away memory that no thread uses is safe from 1.22. On 1.21 and
  earlier, never make the slot smaller once you've used a thread: it can crash
  the program, even after they've all ended.
- **Touch no more than about 32 MB on core 0 between two polls.** RISC OS maps
  those pages out one by one at `Wimp_Poll`, and the desktop waits: normally
  4 to 5 ms a MB on the ARMX6, and up to 92 while workers stream memory. Let
  the workers fill and read the big buffers. If core 0 must do it, do a piece
  at each poll.
- **Keep threads' data apart.** Two cores writing within the same 64 bytes
  slow each other down.
- **Generated code:** call `OS_SynchroniseCodeAreas` with a range (r0 = 1), of
  only what you wrote. It's done on the worker, for every core: about 1.3 µs
  for 4 KB on a Pi 4 and 20 µs on an ARMX6. Without a range every core's cache
  is cleaned through core 0, 16 and 65 µs from 1.24.
- **Memory shared with a device:** `MWC_CacheOp` cleans or invalidates a range
  from a worker.
- **When RISC OS moves memory,** MWC holds the threads that use it, for about
  20 µs on a Pi 4 and 99 µs on an ARMX6. You don't have to do anything. (If
  RISC OS crashes in the middle, they go on after 3 seconds, from 1.27.)

  ![A page move with threads running](images/mwc-page-move.png)

## 13. Faults

A data abort or undefined instruction on a worker stops **that thread only**.
The machine and the other threads carry on. `*MWCInfo` keeps the last three,
with their addresses.

- **UnixLib** reports it to the program as a signal on core 0.
- **MWCJobs** gives -1 from `mwcj_poll`.
- **With the SWIs,** the thread's state is 5, and `MWC_ThreadInfo` says what
  and where. `MWC_SetFaultWord` names a word that MWC sets when it happens.

**To handle faults on the thread itself,** as a language runtime might, set
`UnixLib$MWCFaults` to 1. Your SIGSEGV or SIGILL handler then runs on the
faulting thread, and can return and carry on. Underneath are
`MWC_SetFaultEntry` and `MWC_ResumeContext`.

**A late abort is different.** The processor can report a refused memory access
some time after it: FSR &406 or &1406, with an address that means nothing. The
instruction it names isn't the cause, and may not even be in the right program.
From 1.21, MWC keeps one that arrives between threads away from the next
thread, and `*MWCInfo` says which thread ran on that core last. If you see one,
look there for a write to a device register, or to memory that has been given
back.

## 14. Getting the speed

1. **Give each thread enough to do.** Starting a thread costs 10 to 36 µs, and
   a whole small job up to about 50 µs. Make pieces take much longer than that,
   and keep threads for reuse.
2. **Cut the work into more pieces than there are cores.** The cores then
   finish together.
3. **Hold locks briefly.** Work outside the lock, and add up inside it.
4. **Keep SWIs out of the loop.** `*MWCInfo` lists the ones that cost most.
5. **Work within the caches.** All the cores share one path to main memory.
6. **Block, don't spin.** A spinning thread takes a core from one with work.
7. **Leave the user's core alone.** The more you move off core 0, the quicker
   the desktop feels.

If a program gets **slower** with MWC, it's usually small pieces, one lock
that everything waits for, or SWIs in the loop. Compare with your own off
switch, then look at `*MWCInfo`.

## 15. Differences between machines

![Which MWC loads](images/mwc-which-build.png)

| | Raspberry Pi 4, 400, CM4 | i.MX6 (ARMX6) | RISC OS on Linux |
|---|---|---|---|
| Worker cores | 3 | 3 on a Quad | One fewer than Linux has |
| Tested on | One Pi 4 | One ARMX6 | A Pi 4, and an emulator |
| Speed on one core | 1 | About a quarter to a half of the Pi 4's in most tests | |
| Main memory, read by core 0 | 3,792 MB/s | 393 MB/s | |
| CPU clock with worker threads | As usual | Held at 852 MHz (`MWC$ClockCap`) | As usual |
| Reading the counter in user mode | One instruction | A trap: use `MWC_ReadCounter` in a loop | One instruction |
| Priority | Strict | Strict | A share, by weight |
| Unaligned loads and stores | Allowed | Fault, so UnixLib does them slowly | Depends on the machine |

- **The same program runs on all three.** The SWIs and levels are the same.
- **Other multicore boards aren't supported.** From 1.19, MWC refuses to
  load on a Pi 2, Pi 3 or Zero 2, or a board that isn't a Pi or an i.MX6. 1.18
  didn't check, so don't load that one there.
- **On the ARMX6,** keep loads and stores aligned, and keep loops within its
  1 MB shared L2 cache. Its [clock cap](../README.md#the-armx6s-clock-cap)
  matters if programs crash there.

## 16. Testing and finding problems

### Test both ways
1. With MWC loaded. `*MWCInfo` should show your threads made and finished, and
   none faulted.
2. Without it: quit the program, then `*RMKill MWC`, and run it again.
3. With your own switch, such as `MyApp$NoMWC`, to compare speeds.

The answers must be the same each time. Run each many times: a fault in
sharing may show once in a hundred runs.

### What to look at
- **!Cores** shows each core's load, and every worker thread with its name,
  core, priority and time.

  ![The Threads tab of !Cores](../jobs/MWCJobs/images/cores-threads-mwcjobs.png)

- **`*MWCInfo`** shows threads, faults, the most costly forwarded SWIs and how
  long they waited. `*MWCInfo reset` starts those counts again.
- **`*MWCKill <handle>`** or **`*MWCKill all`** stops threads that are stuck.
- **`UnixLib$LockStats`** set to a file name shows who waits longest for
  UnixLib's main lock.

### Common problems

| What you see | Look for |
|---|---|
| **The machine crashes or locks up as MWC loads, or soon after** | **Another multicore module. Take it out of the boot sequence and restart** |
| No faster than one core | Threads still on core 0 (`*MWCInfo` counts none); pieces too small; a SWI in the loop |
| Only one worker core busy | One thread, or one lock held most of the time |
| Works without MWC, wrong answers with it | Shared data without a lock |
| Works without MWC, faults with it | DDE floating point, the C library in a job, a stack too small, or a library built with old headers |
| Works with MWC, hangs without it | A thread spinning while it waits for another |
| Works with MWC, "undefined instruction" without it | VFP on core 0 with no context: call `mwcj_vfp (1)` in a DDE or BASIC program |
| The desktop is slow | Waiting for a worker on the main thread, or a flood of forwarded SWIs |
| The desktop stops while a worker reads files | MWC before 1.19, or a program linked with UnixLib before 5.0.3.17 |
| `poll` or `select` on a worker is about 20 ms late | A program linked with UnixLib before 5.0.3.17 |
| `pthread_join` never returns | A program linked with UnixLib before 5.0.3.17, or before 5.0.3.19 if the thread ended without `pthread_exit` |
| A thread stops on another core, with no message, and the program waits for ever | A fault that wasn't reported: MWC before 1.21, or a program linked with UnixLib before 5.0.3.18 |
| A data abort at an instruction that can't cause one, FSR &406 or &1406 | A late abort, from an earlier access: see section 13 |
| On RISC OS on Linux, a thread stops with an "undefined instruction" at an `MRS CPSR` | RISC OS on Linux rewrites that instruction for core 0. Test V, C, N or Z with conditional instructions instead |
| On RISC OS on Linux, no more threads after many have come and gone | RISC OS before 5.31-50: update it, and restart |
| "MWC is in use" from `*RMKill` | A program that used MWC is still running: quit it |
| "The worker cores run a different MWC" | A thread left over from a killed program: load the running version again, then the new one, or restart |

## 17. Before you release

- [ ] It works with MWC loaded, and without.
- [ ] It gives the same results both ways.
- [ ] It doesn't load MWC, or any other multicore module, itself.
- [ ] `!Help` says that MWC makes it faster, that it isn't needed, and that
      **no other multicore module may be loaded at the same time**.
- [ ] It has a switch to turn MWC off.
- [ ] Every way out, errors included, stops its threads.
- [ ] Threads have names.
- [ ] You've tried it on a Pi 4 and an i.MX6, if you say it runs on both.

## 18. Reference

### SWIs
The chunk is &5B140. X forms add &20000.

| Offset | SWI | Level | Purpose | From |
|---|---|---|---|---|
| 0 | `MWC_Info` | 1 | Version, worker cores, level | Anywhere |
| 1 | `MWC_ThreadCreate` | 1 | Start a thread | Anywhere |
| 2 | `MWC_ThreadExit` | 1 | End the calling thread | Worker |
| 3 | `MWC_FutexWait` | 1 | Sleep on a word | Worker |
| 4 | `MWC_FutexWake` | 1 | Wake sleepers | Anywhere |
| 5 | `MWC_Yield` | 1 | Let another thread run | Worker |
| 6 | `MWC_ThreadInfo` | 1 | A thread's state, result or fault | Anywhere |
| 7 | `MWC_ThreadFree` | 1 | Free an ended thread | Anywhere |
| 8 | `MWC_Kill` | 1 | Stop one thread, or all of the task's | Anywhere |
| 9, 10 | `MWC_Park`, `MWC_Resume` | 1 | Hold and release the task's threads | Core 0 |
| 11 | `MWC_TaskExit` | 1 | Stop and free all the task's threads | Core 0 |
| 12 | `MWC_Refresh` | 1 | The task's memory changed | Core 0 |
| 13 | `MWC_SetFaultWord` | 1 | A word to set when a thread faults | Core 0 |
| 14 | `MWC_ReadCounter` | 1 | The counter, and its rate (level 15) | Anywhere |
| 15, 16 | `MWC_ReadStats`, `MWC_EnumThreads` | 2 | For monitors | Core 0 |
| 17, 18 | `MWC_SetThreadName`, `MWC_ReadThread` | 3 | Names and details | 17 anywhere, 18 core 0 |
| 19 | `MWC_ReadCore0` | 4 | Core 0's time for each task | Core 0 |
| 20 | `MWC_CacheOp` | 5 | Clean or invalidate a range. r0 = 4: every core's L1 cache (level 17) | Anywhere; r0 = 4 on core 0 |
| 21 | `MWC_Core0Wait` | 5 | Core 0 sleeps until a wake or an interrupt | Core 0 |
| 22, 23 | `MWC_ThreadSuspend`, `MWC_ThreadResume` | 6 | Stop and restart a thread | Anywhere |
| 24 | `MWC_SetForwardWord` | 7 | A poll word for forwarded SWIs | Core 0 |
| 25 | `MWC_CurrentCore` | 9 | Which core, which thread | Anywhere |
| 26, 27 | `MWC_SetFaultEntry`, `MWC_ResumeContext` | 14 | Handle faults on the thread | 26 core 0, 27 worker |
| 28 | `MWC_SetPriority` | 16 | Set or read a priority | Anywhere |

### Thread states

| State | Meaning | Ended? |
|---|---|---|
| 0 | Ready to run | No |
| 1 | Running | No |
| 2 | Asleep on a futex | No |
| 3 | Finished | **Yes** |
| 4 | Killed | **Yes** |
| 5 | Faulted | **Yes** |
| 6 | Waiting for core 0 to run its SWI | No |
| 7 | Core 0 is running its SWI | No |
| 8 | Suspended | No |

### UnixLib

| Call or variable | Purpose |
|---|---|
| `pthread_mwc_default_np (1)` | Send every thread made from now on to the workers |
| `pthread_attr_setmwc_np (&attr, on)` | Choose for one thread: 1 a worker, 0 core 0 |
| `pthread_attr_getmwc_np (&attr, &on)` | Read that back |
| `pthread_setname_np`, `pthread_setschedparam` | Name and priority |
| `sysconf (_SC_NPROCESSORS_ONLN)` | Worker cores + 1, once the program has asked for MWC with `pthread_mwc_default_np` or `UnixLib$MWC`. Not if it only uses `pthread_attr_setmwc_np` |
| `pthread_mwc_workers_np ()` | The worker cores a thread can ask for, 0 without MWC. It changes nothing (5.0.3.19) |
| `UnixLib$MWC` | 1: as `pthread_mwc_default_np (1)`, for programs started while it's set |
| `UnixLib$MWCFaults` | 1: fault handlers run on the faulting thread |

### Commands

| Command | Purpose |
|---|---|
| `*MWCInfo [reset]` | Cores, threads, faults, forwarded SWIs |
| `*MWCKill <handle> \| all` | Stop threads |
| `*MWCClockCap [<MHz> \| off]` | The i.MX6's clock cap |
| `*MWCVoltage` | The i.MX6's clock, voltages, and count of supply dips, with the clock capped and not |

The rest are for finding faults in MWC itself: see [the README](../README.md#commands).

### System variables

| Variable | Set by | Meaning |
|---|---|---|
| `MWC$Version`, `MWC$Level`, `MWC$Cores` | MWC, while loaded | `1.35`, `17`, `4` |
| `MWC$ClockCap` | You, before loading (i.MX6) | The cap in MHz, or `off` |

### Limits
- 255 worker threads at once, for the whole machine.
- **One multicore module at once.**
- Thread names: 15 characters.
- `MWC_CacheOp`: 256 MB a call.

### Errors
Numbers are &824400 plus the number in [INTERFACE.md](../INTERFACE.md#errors).
Test V, not the number. The ones you're likeliest to meet:

| Error | What to do |
|---|---|
| MWC can't run beside the SMP module | Only one multicore module may be loaded: take one out and restart |
| MWC is in use | Quit the programs that have used it |
| MWC: too many threads | Fewer threads, or wait for some to end |
| MWC: that thread hasn't finished | Wait for state 3, 4 or 5 before freeing it |
| MWC: Wimp_Poll can't be called from a worker thread | Poll from the main thread |
| MWC: a thread can't end its own task | `OS_Exit` on a worker: tell the main thread, and end there |
| MWC: the Raspberry Pi 2, 3 and Zero 2 aren't supported yet | Use a machine from section 15 |

### More to read
- [`AI-GUIDE.md`](AI-GUIDE.md): the rules and recipes for an AI coding agent, in
  one file to copy into your project.
- [`INTERFACE.md`](../INTERFACE.md): the full interface, level by level.
- [The MWCJobs guide](../jobs/MWCJobs/Guide.md): DDE C, GCC and BBC BASIC.
- [`APP-GUIDE.md`](APP-GUIDE.md): keeping worker threads away from core 0.
- [`WHY-SLOWER-THAN-ONE-CORE.md`](WHY-SLOWER-THAN-ONE-CORE.md): how the early
  slow cases were found and put right.
- [`CHANGELOG.md`](../CHANGELOG.md): what each version changed.
