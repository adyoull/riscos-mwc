# MWCJobs developer guide

Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

How to make a native RISC OS program use every core: DDE C, GCC C or BBC
BASIC, without UnixLib. The examples come from the `Examples` and `Mandel`
programs in this folder, which were run on a Raspberry Pi 4 and an ARMx6 with
MWC 1.18 on 22 December 2026.

A program written with pthreads doesn't need this: UnixLib already puts its
threads on the worker cores when it's asked to.

**Only one multicore module at a time.** MWCJobs uses MWC. Don't load any other
module that uses the processor's other cores as well, and tell your users the
same: RISC OS will crash.

**Contents:** [What it does](#1-what-it-does) ·
[A first job in C](#2-a-first-job-in-c) · [In a desktop program](#3-in-a-desktop-program) ·
[Floating point](#4-floating-point-vfp-and-neon) · [Locks](#5-locks-several-items-one-total) ·
[SWIs](#6-swis-from-a-job) · [BASIC](#7-bbc-basic) · [Rules](#8-the-rules) ·
[Speed](#9-getting-the-speed) · [When it goes wrong](#10-when-it-goes-wrong) ·
[Reference](#11-reference)

## 1. What it does

RISC OS runs on core 0. MWC runs programs' threads on the others. MWCJobs is
the short way to use them: you give it a function and a number of items, and
it calls the function once for each item, on every worker core at once.

![How a job runs](images/mwcjobs-how-it-works.png)

The same program works without MWC. The items are then done on core 0, a few
at a time, each time you call `mwcj_poll`.

It suits work that splits into pieces that don't depend on each other: the
rows of a picture, the blocks of a file, the entries of a table.

![The C demo on a Pi 4](images/mwcjobs-dde-c-pi4.png)

*`RunC` on a Pi 4: one worker core, then three.*

## 2. A first job in C

Include `h.mwcjobs`, and link with the library. Nothing needs assembling.

**DDE:** run `SetPath` once, so that `MWCJobs:` means this folder. Then:

```
cc -c -apcs 3/32bit -IC:,MWCJobs: -o o.prog c.prog
link -aif -o Prog o.prog MWCJobs:o.MWCJobsLib C:o.stubs
```

**GCC:** the library is in the DDE's format, so add `c.mwcjobs` to your program
instead. You can do that with the DDE too, if you'd rather not use the library.

The library adds about 4 KB, and the program you give out needs no extra files.
It's for applications: it isn't built for use inside a module.

```c
#include "mwcjobs.h"

struct picture { int width; int *pixels; };

static void row (void *arg, int y)          /* runs on any core */
{
  struct picture *p = arg;
  int x, *out = p->pixels + y * p->width;
  for (x = 0; x < p->width; x++)
    out[x] = colour_at (x, y);              /* your calculation */
}

int draw (struct picture *p, int height)
{
  mwcj_job *job = mwcj_start (row, p, height, 0);   /* 0: every worker core */
  int result;
  if (!job) return -1;                      /* no memory */
  result = mwcj_wait (job);                 /* core 0 does rows too */
  mwcj_end (job);
  return result;                            /* 0, or MWCJ_FAILED if row crashed */
}
```

- **`arg`** is one pointer for the whole job. Put what every item needs in a
  struct, and keep it until the job has ended.
- **The item number** says which piece to do. Items run in any order.
- **Each item writes its own memory:** here, its own row. If items must share
  something, use a lock (section 5).

`mwcj_wait` holds the desktop up until the job is done. That's right for a
command-line program, or a job of a few centiseconds. A desktop program with
a longer one should poll.

## 3. In a desktop program

Start the job, go back to `Wimp_Poll`, and look at it on null events:

```c
    case 0:                                 /* null event */
      if (job && (left = mwcj_poll (job, 5)) <= 0)
        {
          mwcj_end (job); job = 0;
          if (left < 0) report ("The job crashed"); else show_result ();
        }
      break;
```

- **`mwcj_poll (job, 5)`** returns how many items are left. With MWC it only
  looks. Without MWC it does items for about 5 centiseconds, and that's the
  only place the work gets done, so keep calling it.
- **Test for `<= 0`,** not `== 0`. A job that crashed returns -1 every time.
- **Show progress** by redrawing now and then with what's finished so far, as
  the Mandelbrot demo does.
- **Stop early** with `mwcj_end (job)` at any time, such as when the user
  closes the window. It waits for the items under way.

### Sleeping until it's done

A program can sleep in the Wimp instead of taking null events. The Wimp
watches the job's poll word and wakes the program with event 13:

```c
  do
    {
      /* no null events (bit 0); bit 22: wake me when the word in r3 isn't 0 */
      wimp (0x400C7, 1 | 1 << 22, (int) b, 0, (int) mwcj_pollword (j), o);
      if (o[0] == 13) { wakes++; left = mwcj_poll (j, 5); } else { others++; left = 1; }
    }
  while (left > 0);
```

(`wimp` is a small wrapper that passes r0 to r3: see `c.examples`.) In the
test the word woke the program once, when the job ended.

- **Without MWC** the word is 1 from the start, so the Wimp keeps coming back
  and `mwcj_poll` keeps doing the work. The same loop serves both.
- **A crash doesn't set the word.** If your function might crash, use
  `Wimp_PollIdle`, take null events every second or so, and call `mwcj_poll`
  on those too.
- **`mwcj_pollword`** gives 0 if there was no RMA for the word.

## 4. Floating point: VFP and NEON

Each worker thread has its own VFP and NEON registers, ready to use. What
matters is what your compiler produces:

| You write | In a job |
|---|---|
| GCC C, `float` and `double` | Works: it's VFP |
| DDE C, `float` and `double`, built in the ordinary way | **Doesn't work.** The compiler makes FPA instructions, which RISC OS emulates on core 0 only |
| DDE C, `float` and `double`, built with MWCCLib | Works, with the maths functions: see [below](#dde-c-with-mwcclib) |
| DDE C, `float` and `double`, with `/softfp` and apcs_softpcs | Works for most things: see [below](#dde-c-with-apcs_softpcs) |
| DDE C, whole numbers or fixed point | Works, `long long` too |
| ObjAsm VFP or NEON, called from DDE C | Works |
| VFP or NEON in BASIC's assembler | Works |

The examples use double precision. NEON uses the same registers but isn't
in the examples.

### Core 0 needs a VFP context

Core 0 runs your function too, in `mwcj_wait` and when there's no MWC. There
it needs a VFP context, which a DDE or BASIC program doesn't have. Ask for one
at the start, and give it back before the program ends:

```c
  if (!mwcj_vfp (1)) ...                    /* no VFP on this machine */
  ...
  mwcj_vfp (0);
```

The Wimp switches contexts with the tasks. A GCC program linked with UnixLib
already has one, and calling `mwcj_vfp` does no harm.

### DDE C with MWCCLib

[MWCCLib](https://github.com/adyoull/riscos-mwcclib) makes the DDE's compiler use VFP for
`float` and `double`, on core 0 and on the workers. You change how the program is
built, not its source. It's a separate download, and it doesn't need MWC. With
its folder's place in `MWCCLib$Path`:

```
cc -c -c99 -Otime -zpz0 -apcs 3/32bit/softfp -jMWCCLib:,C: -IMWCJobs: -o o.myjob c.myjob
link -aif -o MyProg o.myjob MWCJobs:o.MWCJobsLib MWCCLib:o.MWCCLib
```

- **Delete all the old object files first.** A program with some files built each
  way links without an error, and gives wrong answers.
- **The linker warns of a "calling standard conflict"** for `main`, `printf` and others.
  That's expected.
- **Fine in a job:** sums, the maths functions, `sprintf`, `sscanf` and `strtod`.
  Still not: `printf`, files, `malloc`, `_kernel_swi` and the Wimp.
- **Without MWC** the same program works on core 0.
- [Its guide](https://github.com/adyoull/riscos-mwcclib/blob/main/docs/DEVELOPER-GUIDE.md#worked-example-4-using-the-worker-cores)
  has a complete example with MWCJobs. Four million `exp` calls took 0.29 s on core 0 and
  0.07 s on all four cores of a Pi 4, and 0.87 and 0.21 s on an ARMX6. The ordinary build took
  24 and 41 s, on core 0 only.

If you already use Stuart Swales' apcs_softpcs, that works too:

### DDE C with apcs_softpcs

Stuart Swales' apcs_softpcs library lets the DDE's compiler use VFP for `float`
and `double`:

```
cc -c -c99 -apcs 3/32bit/softfp -IC:,MWCJobs: -o o.myjob c.myjob
link -aif -o MyProg o.myjob MWCJobs:o.MWCJobsLib o.apcs_softpcs_float_lib o.apcs_softpcs_lib C:o.stubs
```

**`c.softfp` is a complete example,** with sums and maths functions. `BuildSoftFP`
makes it and `RunSoftFP` runs it. Copy the library in first: it's in Stuart's
`linpack.zip`, and `BuildSoftFP` says which files. The job is plain C:

```c
static void ripples (void *arg, int y)
{
  struct pond *p = arg;
  double *h = p->height + y * W, dx, dy = (double) (y - H / 2) / 16.0, r, s;
  int x;
  for (x = 0; x < W; x++)
    {
      dx = (double) (x - W / 3) / 16.0; r = sqrt (dx * dx + dy * dy);
      dx = (double) (x - 2 * W / 3) / 16.0; s = sqrt (dx * dx + dy * dy);
      h[x] = sin (3.0 * r) * exp (-r / 8.0) + sin (3.0 * s) * exp (-s / 8.0);
    }
}
```


- Include `apcs_softpcs.h` after `math.h`. Files that pass floating point values
  to each other must all be compiled with `/softfp`. The linker's "calling
  standard conflict" warnings are expected.
- **Before the first job,** call `apcs_softpcs_initialise` and check that bits 0
  and 1 of its answer are set (VFP, and VFPSupport's functions: it needs an
  up-to-date VFPSupport). If not, the library uses FPA, which stops a job: use
  `MWCJ_CORE0`.
- **While a job is running,** don't call `apcs_softpcs_post_poll`: it clears the
  table of functions the workers are using.
- Call `apcs_softpcs_finalise` before the program ends.
- The library makes the VFP context, so `mwcj_vfp` isn't needed, unless your own
  assembler uses d16-d31.

Tested on a Pi 4, 9,600 answers for each, compared with core 0's bit for bit.
These are the `double` versions:

| On a worker | |
|---|---|
| **The same** | `+ - * /`, comparisons, conversions to and from 32-bit integers, `fabs`, `sqrt`, `ceil`, `floor`, `trunc`, `round`, `fmod`, `fmax`, `fma`, `hypot`, `cbrt`, `exp`, `log`, `log10`, `log2`, `pow`, `sin`, `cos`, `tan`, `asin`, `acos`, `atan`, `atan2` |
| **Only for some values** (from the code) | `tanh`: stops the job beyond about 27 either way, or very near 0. `long long` to `double`: only if it fits exactly (up to 2^53). `double` to `long long`: stops the job if there's a fraction |
| **Stops the job** | `cosh`, `sinh`, `lrint`, `remainder`, `exp2` |

Test anything else before you rely on it. Some `float` versions, such as `log2f`
and `fmaf`, use FPA.

**Speed:** `c.softfp` on 29 December 2026, with MWC 1.27 (seconds). Every run gave
the same answers.

| | Core 0 alone | 3 workers | 3 workers and core 0 |
|---|---|---|---|
| Pi 4, Mandelbrot (up to 1,000 steps a point) | 3.73 | 1.22 | 0.94 |
| Pi 4, ripples (`sqrt`, `sin`, `exp`) | 0.43 | 0.14 | 0.10 |
| ARMx6, Mandelbrot | 10.02 | 3.42 | 2.60 |
| ARMx6, ripples | 1.42 | 0.49 | 0.37 |

At up to 200 steps, the Mandelbrot set took the Pi 4 0.90 s on core 0 and 0.28 s
on three workers. With the DDE's own FPA doubles that takes about 12 s. In ObjAsm
it's faster still: see the table [below](#gcc).

### DDE C with an ObjAsm routine

The function can be the assembler routine itself. This is `s.vfprow`, a row of
the Mandelbrot set (the middle is left out here):

```
        AREA    |C$$code|, CODE, READONLY
        EXPORT  vfprow
        ARM
vfprow
        PUSH    {r4, r5, lr}
        LDMIA   r0, {r2, r3, r4}        ; width, max, counts
        MUL     r5, r1, r2
        ADD     r4, r4, r5, LSL #2      ; this row's counts
        VLDR    s0, [r0, #12]           ; x
        ...
        VCVT.F64.F32 d0, s0             ; cr
        ...
        POP     {r4, r5, pc}
        END
```

```c
extern void vfprow (void *arg, int y);
job = mwcj_start (vfprow, &view, 480, 0);
```

- **Pass `float`, not `double`, from DDE C.** The DDE stores a double with its
  two words the other way round from VFP's. A `float` is the same in both, and
  the routine can make a double of it.
- **Assemble with** `objasm -cpu Cortex-A8 -apcs 3/32bit`. The `ARM` line
  selects the modern syntax.
- **The linker warns** of a "calling standard conflict" and an "attribute
  difference = {VFP}": FPA and VFP code are in one program. That's safe here
  because no floating point value is passed in a call.
- **Registers:** use d0–d7 and d16–d31 freely. Keep d8–d15 if you use them.

### GCC

Nothing special: write it in C.

```c
static void vfprow (void *arg, int y)
{
  struct view *v = arg;
  int *p = v->counts + y * v->width, x, n;
  double cr, ci = v->y - y * (double) v->step, zr, zi, a, b;
  for (x = 0; x < v->width; x++)
    {
      cr = v->x + x * (double) v->step;
      for (zr = cr, zi = ci, n = 0; n < v->max; n++)
        {
          a = zr * zr; b = zi * zi;
          if (a + b > 4.0) break;
          zi = 2 * zr * zi + ci; zr = a - b + cr;
        }
      p[x] = n;
    }
}
```

**Measured** (640 × 480, up to 1,000 steps a point, seconds):

| | Core 0 alone | 3 workers | 3 workers and core 0 |
|---|---|---|---|
| Pi 4, DDE C and ObjAsm | 0.52 | 0.17 | 0.13 |
| Pi 4, GCC | 0.56 | 0.18 | 0.14 |
| ARMx6 (at 948 MHz), DDE C and ObjAsm | 2.57 | 0.90 | 0.67 |

## 5. Locks: several items, one total

Two cores adding to the same number at once can lose one of the additions. Put
a lock round it. The lock is a word that starts as 0:

```c
struct totals { int lock, count, sum, biggest; };

static void adding (void *arg, int i)
{
  struct totals *t = arg;
  unsigned int n = i; int steps = 0;
  while (n > 1) { n = n & 1 ? 3 * n + 1 : n >> 1; steps++; }  /* the work */
  mwcj_lock (&t->lock);
  t->count++; t->sum += steps;
  if (steps > t->biggest) t->biggest = steps;
  mwcj_unlock (&t->lock);
}
```

- **Do the work outside the lock** and only add up inside it.
- **A worker thread that has to wait sleeps,** using MWC's futex SWIs, which
  stay on the worker core. A lock nobody else wants costs no SWI at all.
- **Don't make a SWI, or take a second lock, while holding one.** Two threads
  that take two locks in opposite orders stop for ever.
- **Often you don't need one.** Give each item its own place in an array and
  add them up on core 0 afterwards.

The test does 100,000 of these on three workers and core 0 together, and the
totals match core 0's exactly.

## 6. SWIs from a job

A job may call SWIs. There are two kinds:

| SWI | Where it runs | Cost |
|---|---|---|
| MWC's futexes, `MWC_Yield`, `MWC_ReadCounter`, `MWC_CacheOp`, `MWC_CurrentCore`; `OS_ReadMonotonicTime`; `OS_SynchroniseCodeAreas` for a range | On the worker core | Small |
| Everything else | On core 0, while the thread waits | A few µs of core 0, and a wait that can be milliseconds when other tasks are busy |

In C, use `mwcj_swi`. In code that already has `_kernel_swi`, change the name to
`mwcj_kernel_swi`. Each item here reads its own block of a file and works out a
checksum:

```c
static void block (void *arg, int i)
{
  struct sums *s = arg; int r[10], k, n; unsigned int c = 0;
  unsigned char *p = (unsigned char *) s->buffer + i * BLOCK; const char *e;
  memset (r, 0, sizeof r);
  r[0] = 3; r[1] = s->file; r[2] = (int) p; r[3] = BLOCK; r[4] = i * BLOCK;
  e = mwcj_swi (0x0C, r);           /* OS_GBPB 3: read from this place in the file */
  if (e || r[3]) { s->error = e ? e : "short file"; return; }
  for (n = 0; n < 20; n++) for (k = 0; k < BLOCK; k++) c = (c << 5 | c >> 27) ^ p[k];
  s->sum[i] = c;
}
```

- **Errors come back** as the error's text, and nothing is raised. 0 means it
  worked. Copy the text if you need to keep it: a later error can replace it.
- **Don't use `_kernel_swi`, `_swi` or `_swix` in a job.** They belong to the C
  library, whose own data isn't set up for use on a worker.
- **Open the file on core 0** before the job, and use calls that say where to
  read (`OS_GBPB` 3), so that threads don't move each other's place.
- **Never from a job:** `Wimp_...`, drawing and VDU SWIs, `OS_Exit`,
  `OS_EnterOS`, or a SWI that calls your program back.

### Is it worth it?

Only if there is real work to go with the SWI. The example, with 32 blocks of
64 KB, in seconds:

| | Core 0 alone | 3 workers | 3 workers and core 0 |
|---|---|---|---|
| Pi 4 | 0.14 | **0.16** | 0.12 |
| ARMx6 | 0.22 | 0.11 | 0.08 |

On the Pi 4 the workers were slower than core 0 by itself: the reading is done
by core 0 either way, and the checksum is too quick to make up for the
waiting. Read on core 0 and give the workers the calculation when you can.

## 7. BBC BASIC

BASIC itself can't run on another core. The routine is written in its
assembler, and the rest of the program stays in BASIC.

![The BASIC demo on a Pi 4](images/mwcjobs-basic-pi4.png)

```
LIBRARY "<MWCJobs$Dir>.MWCJobs"
PROCmwcj_init
...
PROCmwcj_start(row%,params%,height%,0)
REM then on each null event:
left%=FNmwcj_poll(5)
IF left%<=0 THEN PROCmwcj_end
```

The routine is called with R0 = `params%` and R1 = the item. Keep R4 to R11
and R13, and return to the address in R14:

```
.row%
STMFD R13!,{R4,R5,R14}
LDMIA R0,{R2-R4}
MUL R5,R1,R2
ADD R4,R4,R5,LSL #2
...
LDMFD R13!,{R4,R5,PC}
```

**Floating point:** VFP instructions assemble as usual. BASIC's own reals
aren't in VFP's format, so pass whole numbers with an agreed number of bits
after the point, and divide in the routine:

```
view%!12=-2.25*2^28
...
VLDR S0,[R0,#12]
MOV R5,#1<<28
VMOV S6,R5
VCVT.F64.S32 D3,S6
VCVT.F64.S32 D0,S0
VDIV.F64 D0,D0,D3
```

Call `PROCmwcj_vfp(TRUE)` before the job and `PROCmwcj_vfp(FALSE)` before the
program ends. (The assembler gave "Syntax error" for the fixed-point form
`VCVT.F64.S32 D0,D0,#28`, which is why this divides.)

**A lock:** put `mwcj_mwc%` in your parameters, because the lock needs it in R1:

```
tot%!0=0:tot%!4=0:tot%!8=mwcj_mwc%
...
.adding%
STMFD R13!,{R4,R14}
MOV R4,R0
LDR R1,[R4,#8]
BL mwcj_lock%
LDR R2,[R4,#4]
ADD R2,R2,#1
STR R2,[R4,#4]
MOV R0,R4
LDR R1,[R4,#8]
BL mwcj_unlock%
LDMFD R13!,{R4,PC}
```

**SWIs:** use the X form and check V: `SWI "XOS_GBPB"`.

**Saving:** `LIBRARY` needs the library in BASIC's own format, as it is here.
If you edit it as text, `TEXTLOAD` it and `SAVE` it again.

**Errors:** your error handler should call `PROCmwcj_end` before it stops, so
that no thread goes on using memory BASIC takes back.

## 8. The rules

| A job's function may | It may not |
|---|---|
| Calculate, and read anything the program has set up | Write memory another item uses, without a lock |
| Use `memcpy`, `memset`, `memcmp`, `strlen` | Use `malloc`, `printf`, `fopen` or other C library calls: the library isn't made for two cores at once |
| Use VFP and NEON | Use DDE C's `float` and `double`, unless built with MWCCLib or apcs_softpcs |
| Call SWIs with `mwcj_swi` or `mwcj_kernel_swi`, sparingly | Call the Wimp, draw, or use `_kernel_swi` |
| Use its stack: 16 KB in C, 4 KB in BASIC | Go over it: it can't grow. (`MWCJ_STACK` changes C's; the DDE's checks keep 1 KB of it) |

**While a job is running,** don't free or move memory it uses, and don't make
your program's slot smaller.

## 9. Getting the speed

- **Make items worth their while:** about 50 µs of work or more each. A whole
  tiny job, started and ended, took up to about 50 µs.
- **Have many more items than cores,** so that they all finish together. A
  picture's rows do nicely.
- **Keep to the caches.** The cores share one path to main memory, so work
  that mostly copies big buffers gains less, on the ARMx6 above all.
- **Don't let items write next to each other** in turn. Two cores writing
  within the same 64 bytes slow each other down. A row each is fine.
- **`mwcj_wait`** adds core 0, at the price of the desktop's response.

!Cores shows what's happening. Here several copies of the C demo are running
at once on the Pi 4. All three workers are at 99.9%, with the thread each one
is running, and core 0 is at 3%, so the desktop stays quick:

![!Cores with all three worker cores busy](images/cores-resources-mwcjobs.png)

Its Threads tab lists each program's threads, the core each is on, and the
time it has had:

![The job's threads in !Cores](images/cores-threads-mwcjobs.png)

## 10. When it goes wrong

| What you see | Look for |
|---|---|
| `mwcj_poll` or `mwcj_wait` gives -1 | The function crashed on a worker core. `*MWCInfo` keeps the last three crashes: the address, the pc and lr |
| It works on the workers, and stops with "undefined instruction" without MWC | VFP on core 0 with no context: call `mwcj_vfp (1)` |
| It works on core 0, and crashes on the workers | DDE `float` or `double` in the function (build it with [MWCCLib](#dde-c-with-mwcclib)), a C library call, or too much stack |
| Wrong answers, different each time | Two items writing the same place: give each its own, or use a lock |
| It never finishes | An item that never ends, or a lock not released. `mwcj_end` kills an item that takes over 5 seconds |
| No faster than one core | Items too small, or a SWI in each one. `*MWCInfo` lists the SWIs the threads sent to core 0 |
| `mwcj_cores ()` gives 0 | MWC isn't loaded: try `*Help MWC` |

A crash on core 0 is an ordinary error in your program, so starting the job
with `MWCJ_CORE0` as its number of threads is a good way to find a bug: it
then runs on core 0 alone, as it would without MWC.

**Test both ways** before you release: with MWC, and without it (`*RMKill MWC`
with nothing using it).

## 11. Reference

### C (`h.mwcjobs`)

| Call | What it does |
|---|---|
| `int mwcj_cores (void)` | The number of worker cores; 0 without MWC |
| `mwcj_job *mwcj_start (function, arg, items, threads)` | Starts a job and returns at once. `threads`: 0 for one on each worker core, a number up to 16, or `MWCJ_CORE0`. Gives 0 if there's no memory |
| `int mwcj_poll (job, cs)` | Items left; 0 finished; `MWCJ_FAILED` (-1) crashed. Without MWC, does items for about `cs` centiseconds |
| `int mwcj_wait (job)` | Does items on core 0 too, and returns when all are done: 0 or -1 |
| `int *mwcj_pollword (job)` | The word for `Wimp_Poll`'s r3, or 0 |
| `void mwcj_end (job)` | Stops the job if need be and frees it. Call it once for every job |
| `const char *mwcj_swi (number, r)` | A SWI, on any core: `r[0]` to `r[9]` in and out. 0, or the error's text |
| `_kernel_oserror *mwcj_kernel_swi (number, in, out)` | The same, used like `_kernel_swi`: 0, or the error. Copy the error at once, in the job: another SWI can write over it. `_kernel_NONX` makes no difference, and `_kernel_last_oserror` doesn't know of it |
| `_kernel_oserror *mwcj_kernel_swi_c (number, in, out, carry)` | And the C flag, like `_kernel_swi_c` |
| `void mwcj_lock (int *)`, `mwcj_unlock (int *)` | One thread at a time between them |
| `int mwcj_vfp (on)` | A VFP context for core 0: 1 at the start, 0 at the end. Gives 1 if there is one |

### BASIC (`MWCJobs`)

| Call | What it does |
|---|---|
| `PROCmwcj_init` | Once, first |
| `FNmwcj_cores` | The number of worker cores; 0 without MWC |
| `PROCmwcj_start(routine%,arg%,items%,threads%)` | Starts the job. `threads%`: 0 for one on each worker core, up to 8, or -1 for core 0 |
| `FNmwcj_poll(cs%)` | Items left; 0 finished; -1 crashed |
| `FNmwcj_wait` | Does items on core 0 too: 0 or -1 |
| `PROCmwcj_end` | Always, once a job |
| `PROCmwcj_vfp(on%)` | A VFP context for core 0 |
| `mwcj_lock%`, `mwcj_unlock%` | For `BL`: R0 = the lock word, R1 = `mwcj_mwc%`. R0–R3, R12 and R14 change |

One job at a time in BASIC.

### Building with the DDE

Run the DDE's `!SetPaths`, then `BuildDDE`. It makes the library
(`o.MWCJobsLib`), then `MandelC` and `ExamplesC`, linked with it.
The compiler warns of a "cast between function pointer and non-function
object" in `c.mwcjobs`. That's how it calls its 133 words of assembler. It also
warns of a "Non-ANSI #include <kernel.h>" there and in your own files that
include `mwcjobs.h`. Both are harmless. The files given here were built with
Norcroft C 5.97 (DDE 32d).

### Going further

MWCJobs uses only MWC's published SWIs. For threads that live longer than a
job, or thread priorities, see `INTERFACE.md` and `docs/DEVELOPER-GUIDE.md` in
MWC's own repository.
