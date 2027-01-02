/* A program whose worker's SWI crashes RISC OS on core 0: DeadServe die. Then
   programs of the same size, which often get the same memory: DeadServe check LOG.
   Each says whether its threads ran its own code, and how many threads MWC
   counts as alive. DeadServe die2 crashes in a call that any program's turn may
   run. DeadServe serve LOG SECS, in the desktop, has threads make calls on core 0
   all the while: did they go on being answered as the others crashed? MWCJobs, GCC (see README.md).
   Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "kernel.h"
#include "mwcjobs.h"

static volatile int mark[60];

static void bad (void *arg, int item)
{				/* MessageTrans_GSLookup with text where a file's block should be */
  static char text[256] = "NoToken NoToken NoToken NoToken NoToken NoToken";
  register int r0 __asm__ ("r0") = (int) text; register int r1 __asm__ ("r1") = 0;
  register int r2 __asm__ ("r2") = (int) (text + 128); register int r3 __asm__ ("r3") = 128;
  register int r4 __asm__ ("r4") = 0; register int r5 __asm__ ("r5") = 0;
  register int r6 __asm__ ("r6") = 0; register int r7 __asm__ ("r7") = 0;
  __asm__ volatile ("swi 0x61507" : "+r" (r0) : "r" (r1), "r" (r2), "r" (r3), "r" (r4), "r" (r5), "r" (r6), "r" (r7) : "lr", "cc", "memory");
}

static void bad2 (void *arg, int item)
{				/* OS_SetVarVal of a name that isn't mapped */
  int r[10] = { 0x3FFF0000, 0x3FFF0000, 4, 0, 0 };
  mwcj_swi (0x20024, r);
}

static volatile unsigned any, own; static volatile int stop;
static void calls (void *arg, int item)
{				/* one call that any program's turn may run, and one that needs this program's */
  char t[12]; int r[10];
  while (!stop)
    {
      r[0] = 1; mwcj_swi (0x20042, r); __atomic_fetch_add (&any, 1, __ATOMIC_SEQ_CST);
      r[0] = item; r[1] = (int) t; r[2] = 12; if (!mwcj_swi (0x200D4, r) && r[0] == (int) t) __atomic_fetch_add (&own, 1, __ATOMIC_SEQ_CST);
    }
}

static int serve (const char *log, int secs)
{
  static int none[1]; int b[64], t0, k, ok = 1; unsigned a0 = 0, o0 = 0; _kernel_swi_regs r = { { 310, 0x4B534154, (int) "DeadServe", (int) none } };
  if (_kernel_swi (0x400C0, &r, &r)) return 1;
  mwcj_job *j = mwcj_start (calls, 0, 2, 2); FILE *o = fopen (log, "w"); if (!o || !j) return 1;
  for (k = 5; k <= secs; k += 5)
    {
      _kernel_swi (0x42, &r, &r); t0 = r.r[0];
      do { r.r[0] = 0; r.r[1] = (int) b; _kernel_swi (0x400C7, &r, &r); _kernel_swi (0x42, &r, &r); } while (r.r[0] - t0 < 500);
      fprintf (o, "%d s: %u and %u calls answered\n", k, any - a0, own - o0); fflush (o);
      ok = any != a0 && own != o0; a0 = any; o0 = own;
    }
  stop = 1; while (mwcj_poll (j, 5) > 0) ;
  mwcj_end (j); fprintf (o, ok ? "PASS\n" : "FAIL\n"); fclose (o); return 0;
}

static void good (void *arg, int item)
{
  int k, x = item;
  for (k = 0; k < 200000; k++) x = x * 1103515245 + 12345;
  mark[item] = x | 1;
}

int main (int argc, char **argv)
{
  mwcj_job *j; int k, n = 0, left, live = 0, stuck = 0; _kernel_swi_regs r; FILE *o;
  if (argc > 3 && !strcmp (argv[1], "serve")) return serve (argv[2], atoi (argv[3]));
  if (argc > 1 && !strncmp (argv[1], "die", 3))
    {
      j = mwcj_start (argv[1][3] ? bad2 : bad, 0, 40, 0);		/* several, so others are queued or waiting */
      while (mwcj_poll (j, 5) > 0) ;
      printf ("it didn't crash\n");
      return 1;
    }
  j = mwcj_start (good, 0, 60, 0);
  while ((left = mwcj_poll (j, 5)) > 0) ;
  mwcj_end (j);
  for (k = 0; k < 60; k++) n += mark[k] != 0;
  memset (&r, 0, sizeof r);			/* MWC_EnumThreads: ours are gone, so state 7 is a stuck one */
  while (!_kernel_swi (0x5B150, &r, &r) && r.r[0])
    { live += r.r[3] < 3 || r.r[3] > 5; stuck += r.r[3] == 7; }
  o = fopen (argc > 2 ? argv[2] : "DSLog", "a");
  if (!o) return 1;
  fprintf (o, "%s: %d of 60 items done%s; threads alive in all programs %d, stuck %d\n",
	   n == 60 && !left && !stuck ? "PASS" : "FAIL", n, left ? ", the job stopped" : "", live, stuck);
  fclose (o);
  return 0;
}
