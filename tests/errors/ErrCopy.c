/* A RISC OS call made on a worker core that fails: is the error it gets still
   that error when the worker reads it? The kernel and the modules have a few
   error blocks each, which core 0 can fill again in between. The worker waits
   a moment first, as it would if it lost its turn on the core. MWCJobs, GCC (see README.md).
   ErrCopy [log file]
   Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
#include <stdio.h>
#include <string.h>
#include "kernel.h"
#include "mwcjobs.h"

typedef struct { int num; char text[252]; } err;
typedef struct { int r[10]; } regs;

/* swi with X, r0-r9 in and out: the error, or 0 */
static err *swi (int n, regs *g)
{
  register int r0 __asm__ ("r0") = g->r[0]; register int r1 __asm__ ("r1") = g->r[1];
  register int r2 __asm__ ("r2") = g->r[2]; register int r3 __asm__ ("r3") = g->r[3];
  register int r4 __asm__ ("r4") = g->r[4]; register int r5 __asm__ ("r5") = g->r[5];
  register int r6 __asm__ ("r6") = g->r[6]; register int r7 __asm__ ("r7") = g->r[7];
  register int r12 __asm__ ("r12") = n | 0x20000; int v;
  __asm__ volatile ("swi 0x20071\n\tmovvs %0,#1\n\tmovvc %0,#0"	/* OS_CallASWIR12 */
     : "=r" (v), "+r" (r0), "+r" (r1), "+r" (r2), "+r" (r3), "+r" (r4), "+r" (r5), "+r" (r6), "+r" (r7), "+r" (r12)
     : : "lr", "cc", "memory", "r8", "r9");
  g->r[0] = r0; g->r[1] = r1; g->r[2] = r2;
  return v ? (err *) r0 : 0;
}

#define LOOPS 20000
#define WAIT 400000		/* turns of an empty loop: under 1 ms */
static int sock;
static volatile int wrong[4], first[4], nerr[4], oncore0;
static const char *const kind[4] = { "a socket with nothing to read", "a module that isn't there",
				     "a SWI name that isn't one", "a closed socket" };
static err *fail (int k)
{
  regs g = { { 0 } };
  static char data[8][64]; static char nm[] = "NoSuchModuleHere", sn[] = "No_SuchSWI";
  switch (k)
    {
    case 0: g.r[0] = sock; g.r[1] = (int) data[0]; g.r[2] = 64; return swi (0x41205, &g);
    case 1: g.r[0] = 18; g.r[1] = (int) nm; return swi (0x1E, &g);
    case 2: g.r[1] = (int) sn; return swi (0x39, &g);
    default: g.r[0] = 9999; return swi (0x41210, &g);
    }
}
static err right[4];

static void race (void *arg, int item)
{
  int i; register int core __asm__ ("r0");
  __asm__ volatile ("swi 0x7B159" : "=r" (core) : : "r1", "lr", "cc");	/* MWC_CurrentCore */
  if (core == 0) __atomic_fetch_add (&oncore0, 1, __ATOMIC_RELAXED);
  for (i = 0; i < LOOPS / 200; i++)
    {
      int k = i % 4, w; err *e = fail (k);
      for (w = 0; w < WAIT; w++) __asm__ volatile ("");
      __atomic_fetch_add (&nerr[k], 1, __ATOMIC_RELAXED);
      if (!e || e->num != right[k].num || strcmp (e->text, right[k].text))
	{ if (!__atomic_fetch_add (&wrong[k], 1, __ATOMIC_RELAXED)) first[k] = e ? e->num : -1; }
    }
}

/* What a SWI that's given a block of the program's gives back: bit 0 OS_GenerateError
   gives back that block, 1 with its number and text as they were; 2, 3 the
   same for MessageTrans_ErrorLookup and its buffer. Bits 4 to 7 for blocks in the RMA */
static err *rma;		/* three blocks */
static int given (void)
{
  static err app[3]; int k, ans = 0;
  for (k = 0; k < 2; k++)
    {
      err *b = k ? rma : app, *e; regs g = { { 0 } };
      b[0].num = 0x123456; strcpy (b[0].text, "My own error");
      b[1].num = 0x1E6; strcpy (b[1].text, "NoToken:My own text"); b[2].num = 0; b[2].text[0] = 0;
      g.r[0] = (int) &b[0]; e = swi (0x2B, &g);
      ans |= ((e == &b[0]) | (e && e->num == 0x123456 && !strcmp (e->text, "My own error")) << 1) << 4 * k;
      memset (&g, 0, sizeof g);
      g.r[0] = (int) &b[1]; g.r[2] = (int) &b[2]; g.r[3] = 256; e = swi (0x41506, &g);
      ans |= ((e == &b[2]) << 2 | (e && e->num == b[2].num && !strcmp (e->text, b[2].text)) << 3) << 4 * k;
    }
  return ans;
}

static struct { int given, kept, text, own; } res;
static void rules (void *arg, int item)
{
  err *e[4]; int k;
  res.given = given ();
  for (k = 0; k < 4; k++) e[k] = fail (k);		/* the last four are all still there, */
  for (k = 0; k < 4; k++)
    { res.kept += e[k] && e[k]->num == right[k].num; res.text += e[k] && !strcmp (e[k]->text, right[k].text); }
  for (k = 0; k < 4; k++) res.own += e[k] != e[(k + 1) & 3];	/* each in its own place */
}

int main (int argc, char **argv)
{
  FILE *o = argc > 1 ? fopen (argv[1], "w") : stdout; regs g = { { 0 } }; err *e; int k, bad = 0, on = 1, n, w, here; mwcj_job *j;
  if (!o) return 1;
  setvbuf (o, 0, _IONBF, 0);
  g.r[0] = 2; g.r[1] = 2; e = swi (0x41200, &g); sock = g.r[0];		/* a UDP socket, */
  if (e) { fprintf (o, "no socket: %s\n", e->text); return 1; }
  memset (&g, 0, sizeof g); g.r[0] = sock; g.r[1] = 0x8004667E; g.r[2] = (int) &on; swi (0x41212, &g);	/* not blocking */
  { char a[16] = { 16, 2 }; memset (&g, 0, sizeof g); g.r[0] = sock; g.r[1] = (int) a; g.r[2] = 16; swi (0x41201, &g); }
  fprintf (o, "%d worker cores\n", mwcj_cores ());
  if (mwcj_cores () < 1) { fprintf (o, "MWC isn't loaded: nothing to test\nFAIL\n"); return 1; }
  { regs m = { { 6, 0, 0, 3 * sizeof (err) } }; if (swi (0x1E, &m)) return 1; rma = (err *) m.r[2]; }
  for (k = 0; k < 4; k++)
    if ((e = fail (k)) == 0) { fprintf (o, "%s: no error\n", kind[k]); bad++; }
    else { right[k] = *e; fprintf (o, "%s: &%X %s\n", kind[k], e->num, e->text); }
  here = given ();
  j = mwcj_start (rules, 0, 1, 1); while ((k = mwcj_poll (j, 5)) > 0) ; mwcj_end (j);
  if (k) { fprintf (o, "the job stopped\n"); bad++; }
  fprintf (o, "blocks of the program's own: &%X on a worker, &%X on core 0; last four errors kept: %d of 4, texts %d of 4, apart %d of 4\n",
	   res.given, here, res.kept, res.text, res.own);
  if (res.given != here || res.kept != 4 || res.text != 4 || res.own != 4) bad++;
  fprintf (o, "now with core 0 busy\n");
  j = mwcj_start (race, 0, 60, 0);
  while ((k = mwcj_poll (j, 0)) > 0)			/* core 0: other errors, one after another */
    for (n = 0; n < 200; n++) fail (n % 4);
  if (k) { fprintf (o, "the job stopped\n"); bad++; }
  mwcj_end (j);
  for (n = w = 0, k = 0; k < 4; k++)
    {
      n += nerr[k]; w += wrong[k];
      if (wrong[k]) fprintf (o, "  %s: %d of %d wrong, the first &%X\n", kind[k], wrong[k], nerr[k], first[k]);
    }
  fprintf (o, "while core 0 had other errors: %d of %d wrong\n", w, n);
  if (w || n != 60 * (LOOPS / 200) || oncore0) bad++;
  if (oncore0) fprintf (o, "%d items ran on core 0\n", oncore0);
  memset (&g, 0, sizeof g); g.r[0] = sock; swi (0x41210, &g);
  fprintf (o, "%s\n", bad ? "FAIL" : "PASS");
  if (o != stdout) fclose (o);
  return bad != 0;
}
