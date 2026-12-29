/* A program whose worker's SWI crashes RISC OS on core 0: DeadServe die. Then
   programs of the same size, which often get the same memory: DeadServe check LOG.
   Each says whether its threads ran its own code, and how many threads MWC
   counts as alive. MWCJobs, GCC (see README.md).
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

static void good (void *arg, int item)
{
  int k, x = item;
  for (k = 0; k < 200000; k++) x = x * 1103515245 + 12345;
  mark[item] = x | 1;
}

int main (int argc, char **argv)
{
  mwcj_job *j; int k, n = 0, left, live = 0, stuck = 0; _kernel_swi_regs r; FILE *o;
  if (argc > 1 && !strcmp (argv[1], "die"))
    {
      j = mwcj_start (bad, 0, 40, 0);		/* several, so others are queued or waiting */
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
