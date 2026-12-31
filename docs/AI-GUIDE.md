# Using MWC: instructions for AI coding agents

Copyright (c) 2026 Andrew Youll. MIT licence.

For MWC 1.35, interface level 17. **People:** copy this file into your
project, and tell your agent to read it before it touches threads. In many
tools that means naming it in `AGENTS.md` or your agent's own instructions
file. The full guide is
<https://github.com/adyoull/riscos-mwc/blob/main/docs/DEVELOPER-GUIDE.md>.

**Agents:** MWC is a RISC OS module that runs a program's threads on the
processor's other cores. RISC OS itself runs on core 0 only. MUST and MUST NOT
below are requirements. If a request conflicts with one, say so and stop.

## Rule 1: the program MUST work on one core, without MWC

Most RISC OS machines don't have MWC loaded. There the program must start, do
everything it does with MWC, give the same results, and end cleanly. It may
only be slower.

1. MUST find out **at run time** whether MWC is there. Not at build time, not
   from the machine type, not by asking the user.
2. MUST do the same work on core 0 when it isn't. Don't refuse to start, drop a
   feature or show an error.
3. MUST NOT need MWC in `!Run`: no `RMEnsure MWC`, no `RMLoad MWC`.
4. MUST NOT spin while waiting for another thread. On one core the other thread
   can't run, so the program hangs. Use a mutex, condition variable, semaphore
   or futex.
5. MUST NOT assume that two threads run at the same moment, or in any order.
6. MUST carry on if a thread can't be created: do the work in the caller.
7. MUST use one code path for the work itself. Only where it runs may differ.
8. MUST have a switch that keeps it on one core, such as the system variable
   `MyApp$NoMWC`.

Only a program whose whole purpose is multicore, such as a test of MWC itself,
may need MWC. It must say so and end politely when MWC isn't there. Don't decide
that for yourself: ask the user.

## Rule 2: only one multicore module

Two modules can't share the cores. The hardware won't work properly, and RISC
OS will crash.

- MUST NOT start the cores yourself (`HAL_SMPStartup`), or write, load or
  bundle another multicore module.
- MUST NOT load MWC from the program, or put a copy of it in the application.
  Users install it themselves, in `!Boot.Resources.!Cores`.
- MUST put this in the program's `!Help`: "MWC makes this faster, but it isn't
  needed. Don't load any other multicore module at the same time: the machine
  will crash."

## Rule 3: what a worker thread may do

- MUST NOT call the Wimp, draw, or call `OS_Exit` or `OS_EnterOS`. Pass results
  to the main thread, and let it do that.
- MUST protect everything that threads share and any of them changes, counters
  included. Threads really do run at the same time.
- MUST NOT free memory, make the slot smaller or end the program while a thread
  may still use that memory. Stop or join the threads first.
- MUST give `OS_SynchroniseCodeAreas` a range (r0 = 1) for generated code. The
  whole form cleans every core's cache.
- SHOULD keep what the main thread touches between two `Wimp_Poll`s to about
  32 MB, and leave bigger buffers to the workers. RISC OS maps those pages out
  at the poll, and the desktop waits.
- SHOULD avoid SWIs in loops. Core 0 runs nearly all of them, one at a time.
  Read and write files in blocks of 64 KB or so. SHOULD read on core 0, a block
  at each poll, and give the workers what follows.
- MUST put back anything shared that the program changes, such as the CPU
  speed, on every way out, with MWC or without.
- MUST NOT wait for a worker on the main thread of a desktop program: that
  stops the whole desktop. Look on null events.

## Choose the way in

| The program is | Use |
|---|---|
| C or C++ built with riscos-crossdev and UnixLib | Pthreads (recipe A) |
| DDE C, BBC BASIC, or GCC without threads | MWCJobs (recipe B) |
| A JIT, language runtime or assembler | The SWIs (recipe C) |

First check that MWC can help. The work must split into independent pieces that
each take much longer than 50 microseconds. If it can't, tell the user, and
don't add threads.

## Recipe A: C or C++ with pthreads

Needs UnixLib 5.0.3.16 or later (riscos-crossdev 1.18). Use 5.0.3.19 or later
if it's there: earlier ones can leave `pthread_join` waiting for ever, and
before 5.0.3.17 a worker's file reads can hold up the main thread. Don't use
5.0.3.15.

```c
#include <pthread.h>
#include <stdlib.h>
#include <unistd.h>

/* weak: an older UnixLib still links */
extern int pthread_mwc_default_np (int on) __attribute__ ((weak));

/* How many threads to make. Call it once, before making any. */
static int work_threads (void)
{
  long n;
  if (getenv ("MyApp$NoMWC") || !pthread_mwc_default_np
      || pthread_mwc_default_np (1) != 0)
    return 1;                              /* no MWC: one core */
  n = sysconf (_SC_NPROCESSORS_ONLN);      /* only right after the call above */
  return n > 1 ? (int) n - 1 : 1;          /* one for each worker core */
}

struct job { pthread_mutex_t lock; int next, items; void (*item) (void *, int); void *arg; };

static void *job_thread (void *p)
{
  struct job *j = p;
  for (;;)
    {
      int i;
      pthread_mutex_lock (&j->lock);
      i = j->next < j->items ? j->next++ : -1;
      pthread_mutex_unlock (&j->lock);
      if (i < 0) return NULL;
      j->item (j->arg, i);                 /* outside the lock */
    }
}

/* Do item (arg, 0) to item (arg, items - 1), on whatever cores there are. */
static void run_job (void (*item) (void *, int), void *arg, int items, int threads)
{
  struct job j = { PTHREAD_MUTEX_INITIALIZER, 0, items, item, arg };
  pthread_t th[16];
  int made = 0, i;
  if (threads > 16) threads = 16;
  if (threads > 1)
    for (i = 0; i < threads; i++)
      if (pthread_create (&th[made], NULL, job_thread, &j) == 0)
        made++;
  if (!made) job_thread (&j);              /* one core, or no threads to be had */
  for (i = 0; i < made; i++) pthread_join (th[i], NULL);
}
```

- **`run_job` waits,** so it's for command-line programs. In a desktop program
  keep the threads going, and look for finished work on null events.
- **On one core a desktop program's threads run only while the program has
  control,** not while it's in `Wimp_Poll`. When `work_threads` gives 1, do the
  work in short slices on null events, 5 centiseconds or so each.
- **Keep on core 0** any thread that makes SWIs all the time, such as one
  reading a socket: `pthread_attr_setmwc_np (&attr, 0)`, declared weak too.
- **Name threads** with `pthread_setname_np`, up to 15 characters.
- **Every library linked in** needs UnixLib headers from 5.0.3.13 or later, or
  `errno` is shared between threads.

## Recipe B: DDE C and BBC BASIC with MWCJobs

MWCJobs follows rule 1 for you: without MWC, `mwcj_poll` and `mwcj_wait` do the
work on core 0.

```c
#include "mwcjobs.h"

static void row (void *arg, int y) { /* work out row y, writing only row y */ }

job = mwcj_start (row, &picture, height, 0);   /* 0 back: no memory */

/* on every null event */
if (job && (left = mwcj_poll (job, 5)) <= 0)   /* 0 finished, -1 crashed */
  { mwcj_end (job); job = 0; }
```

- MUST keep calling `mwcj_poll`. Without MWC that's what does the work.
- MUST test `<= 0`, not `== 0`.
- MUST NOT use DDE C's `float` or `double` in the function, unless the whole program
  is built with MWCCLib (https://github.com/adyoull/riscos-mwcclib) or apcs_softpcs, as the MWCJobs
  guide's section 4 says: otherwise they're FPA instructions, which only core 0 can
  run. Whole numbers and VFP from ObjAsm work. GCC's `float` and `double` are fine.
- If the function uses VFP in a DDE or BASIC program, call `mwcj_vfp (1)` at
  the start and `mwcj_vfp (0)` at the end. Without this it works with MWC and
  fails without.
- MUST NOT call the C library in the function, apart from the likes of `memcpy`
  and `memset`. Use `mwcj_swi` or `mwcj_kernel_swi` for a SWI, and `mwcj_lock` for a lock.
- In BASIC the function MUST be assembler. The calls are `PROCmwcj_start`,
  `FNmwcj_poll` and `PROCmwcj_end`.

Guide: <https://github.com/adyoull/riscos-mwc/blob/main/jobs/MWCJobs/Guide.md>

## Recipe C: the SWIs

1. **Look for MWC** with `XOS_SWINumberFromString` and `MWC_Info`. If V is set,
   it isn't there. Don't call `MWC_Info` to find out: from BASIC that stops
   with an error.
2. **`MWC_Info`** gives the worker cores in r1 and the interface level in r8.
   Test that the level is at least what you need, never that it's equal.
3. **`MWC_ThreadCreate`:** r0 entry, r1 argument, r2 top of its stack (8-byte
   aligned), r3 0, r4 thread pointer. The handle comes back in r0.
4. **`MWC_ThreadInfo`:** only states 3, 4 and 5 mean ended (finished, killed,
   faulted). 6, 7 and 8 are still alive.
5. **`MWC_ThreadFree`** when it has ended. Then the stack can be used again.
6. **`MWC_TaskExit`** on every way out, error handlers included, before the
   threads' memory goes.

Start from
<https://github.com/adyoull/riscos-mwc/blob/main/docs/examples/Threads.bas>,
which has the one-core path too. Every SWI is in
<https://github.com/adyoull/riscos-mwc/blob/main/INTERFACE.md>. MUST look a SWI
up there, and MUST NOT guess its registers.

## Before you say it's done

**1. Run the checker** on the source. It finds the common ways to break rules 1
and 2, not all of them:

```
sh check-single-core-safe.sh path/to/source
```

It's at
<https://github.com/adyoull/riscos-mwc/blob/main/docs/examples/check-single-core-safe.sh>.

**2. Answer each of these** with the file and line that shows it:

- Where does the program find out whether MWC is there?
- What runs the work when it isn't?
- What happens if no thread can be created?
- Which data do threads share, and what protects each item?
- What stops the threads on each way out?

**3. Test on RISC OS, in this order:**

| Test | How | Must be |
|---|---|---|
| **One core** | MWC not loaded: a restart without it, or quit its users and `*RMKill MWC` | Everything works |
| **MWC** | MWC loaded | The same results. `*MWCInfo` counts your threads, none faulted |
| **Switched off** | MWC loaded, your switch set | The same results |

The switch isn't a substitute for the first test. Ask the user before you
unload MWC or restart their machine.

**4. Report what you ran.** If you can't run RISC OS, say "not tested without
MWC" and "not tested with MWC", and give the user the table above. MUST NOT
claim that it's single-core safe because the code looks right, or give a speed
that nobody measured.
