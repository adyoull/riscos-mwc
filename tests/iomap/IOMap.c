/* Can MWC's worker threads read memory-mapped IO that core 0 mapped? IOMap <log> <physical address> <offset>
   of a register that counts. It only reads. MWCJobs, GCC. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "kernel.h"
#include "mwcjobs.h"
static unsigned phys, off; static volatile unsigned late, waiting;
static unsigned res[4][16][3];
static unsigned core (void) { int r[10] = { 0 }; mwcj_swi (0x20000 | 0x5B159, r); return r[0]; }
static void rd (volatile unsigned *p, unsigned *o)
{ int k; o[0] = *p; for (k = 0; k < 200000; k++) __asm__ volatile (""); o[1] = *p; o[2] = core (); }
static int map (unsigned flags, unsigned *at)
{ _kernel_swi_regs r; _kernel_oserror *e; memset (&r, 0, sizeof r); r.r[0] = 13 | flags; r.r[1] = phys; r.r[2] = 4096; e = _kernel_swi (0x68, &r, &r); *at = r.r[3]; if (e) printf ("%s\n", e->errmess); return !e; }
static void early (void *a, int i) { rd ((volatile unsigned *) (*(unsigned *) a + off), res[0][i]); }
static void wait_for (void *a, int i) { __atomic_fetch_add (&waiting, 1, __ATOMIC_SEQ_CST); while (!late) ; rd ((volatile unsigned *) (late + off), res[1][i]); }
static void self (void *a, int i)
{ int r[10] = { 13 | 1 << 17 | 1 << 24, (int) phys, 4096 }; if (!mwcj_swi (0x20068, r)) rd ((volatile unsigned *) (r[3] + off), res[2][i]); }
static void priv (void *a, int i) { res[3][i][0] = *(volatile unsigned *) (*(unsigned *) a + off); }
static int show (FILE *f, const char *n, int t, int left, int items)
{ int i, ok = left == 0; fprintf (f, "%s: job %s\n", n, left == 0 ? "finished" : "stopped");
  for (i = 0; i < items; i++) { unsigned *o = res[t][i]; fprintf (f, "  core %u: %08X then %08X\n", o[2], o[0], o[1]); ok &= o[0] != o[1]; } return ok; }
int main (int c, char **v)
{
  FILE *f; unsigned a, b, p; int left, n = mwcj_cores (), ok = 1; mwcj_job *j; _kernel_swi_regs r;
  if (c < 4 || !(f = fopen (v[1], "w"))) return 1;
  phys = strtoul (v[2], 0, 16); off = strtoul (v[3], 0, 16);
  if (!map (1 << 17 | 1 << 24, &a)) return 1;
  fprintf (f, "%d workers; physical %08X, mapped by core 0 for user reads at %08X\n", n, phys, a); fflush (f);
  j = mwcj_start (early, &a, n, 0); while ((left = mwcj_poll (j, 5)) > 0) ; mwcj_end (j); ok &= show (f, "1. mapped before the threads began", 0, left, n); fflush (f);
  j = mwcj_start (wait_for, 0, n, 0);
  memset (&r, 0, sizeof r); while ((int) waiting < n && mwcj_poll (j, 1) > 0) ;
  phys += 0x1000; if (!map (1 << 17 | 1 << 24, &b)) return 1; phys -= 0x1000;	/* a page mapped while they run */
  if (!map (1 << 17 | 1 << 24, &b)) return 1;
  late = b; while ((left = mwcj_poll (j, 5)) > 0) ; mwcj_end (j); ok &= show (f, "2. the address given while the threads were running", 1, left, n); fflush (f);
  j = mwcj_start (self, 0, n, 0); while ((left = mwcj_poll (j, 5)) > 0) ; mwcj_end (j); ok &= show (f, "3. mapped by each thread, with OS_Memory", 2, left, n); fflush (f);
  if (map (0, &p))
    { fprintf (f, "4. mapped in the ordinary way, for privileged code only, at %08X: ", p); fflush (f);
      j = mwcj_start (priv, &p, 1, 1); while ((left = mwcj_poll (j, 5)) > 0) ; mwcj_end (j); fprintf (f, "%s\n", left < 0 ? "the thread stopped, as it should" : "it could read it"); ok &= left < 0; }
  fprintf (f, ok ? "PASS\n" : "FAIL\n"); fclose (f); return 0;
}
