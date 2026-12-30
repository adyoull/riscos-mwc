/* How long RISC OS takes to give out memory page by page, as a GPU driver asks
   for it, while a big program has threads: before and just after the program's
   slot has grown. Then pages of the program's own are moved while its threads
   write to them. GrowMove [log file [last stage]], a slot of 200 MB or more,
   128 MB free. With a last stage (1 to 7) it stops after that one; each stage
   makes a file of its own, LOG1 and so on, so a machine that locks up shows
   on its disc how far it got.
   MWCJobs, GCC (README.md). It makes one dynamic area, and removes it.
   Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <signal.h>
#include "kernel.h"
#include "mwcjobs.h"

#define DA 0x66
#define SLOT 0x400EC
#define NP 2048			/* pages claimed, one a call: 8 MB */
#define WP 64			/* pages each thread writes to */
#define NT 3

/* the area's handler: every reason allowed */
extern void dahandler (void);
__asm__ (".global dahandler\ndahandler: cmp r0, r0\n mov pc, lr\n");

static int area, first, list[NP * 3], last = 99;
static FILE *o;
static const char *log_name;

static int stage (int n)	/* n is done; 1: stop here */
{
  char name[256]; FILE *f;
  if (!log_name || last == 99) return 0;
  sprintf (name, "%.200s%d", log_name, n);
  if ((f = fopen (name, "w")) != 0) fclose (f);
  return n >= last;
}

static void gone (void)		/* the area goes however the program ends (its pages with it) */
{
  _kernel_swi_regs r;
  if (!area) return;
  r.r[0] = 1; r.r[1] = area; area = 0; _kernel_swi (DA, &r, &r);
}
static void stopped (int s) { gone (); signal (s, SIG_DFL); raise (s); }

static int now (void) { _kernel_swi_regs r; _kernel_swi (0x42, &r, &r); return r.r[0]; }

static int slot (unsigned *spare)
{
  _kernel_swi_regs r; r.r[0] = r.r[1] = -1;
  if (_kernel_swi (SLOT, &r, &r)) return -1;
  if (spare) *spare = r.r[2];
  return r.r[0];
}
static int setslot (int size)	/* 1 if it's that size now */
{ _kernel_swi_regs r; r.r[0] = size; r.r[1] = -1; return !_kernel_swi (SLOT, &r, &r) && slot (0) == size; }

/* claim (or with page -1 release) n of the area's pages, a call for each `step` */
static const char *claim (int n, int step, int release)
{
  _kernel_swi_regs r; _kernel_oserror *e; int i;
  for (i = 0; i < n; i++)
    { list[i * 3] = i; list[i * 3 + 1] = release ? -1 : first + i; list[i * 3 + 2] = 0; }
  for (i = 0; i < n; i += step)
    {
      r.r[0] = 21; r.r[1] = area; r.r[2] = (int) (list + i * 3); r.r[3] = n - i < step ? n - i : step;
      if ((e = _kernel_swi (DA, &r, &r)) != 0) return e->errmess;
    }
  return 0;
}

/* NP pages in a row from 1 GB up, all in the free pool (area 6): `first` */
static int find (void)
{
  static int e[64 * 4]; _kernel_swi_regs r; unsigned from; int i, k, ok;
  for (from = 0x40000000u; from < 0xE0000000u; from += 0x400000)
    {
      memset (&r, 0, sizeof r);
      r.r[0] = 12 | 1 << 9; r.r[1] = NP << 12; r.r[2] = 12; r.r[4] = (int) from; r.r[6] = -1;
      if (_kernel_swi (0x68, &r, &r)) return 0;
      first = r.r[3];
      for (ok = 1, i = 0; ok && i < NP; i += 64)
	{
	  for (k = 0; k < 64; k++) { e[k * 4] = -1; e[k * 4 + 1] = first + i + k; e[k * 4 + 2] = -1; e[k * 4 + 3] = 0; }
	  r.r[0] = 25; r.r[1] = 6; r.r[2] = (int) e; r.r[3] = 64;
	  if (_kernel_swi (DA, &r, &r)) return 0;
	  for (k = 0; k < 64; k++) if (e[k * 4] == -1) ok = 0;
	}
      if (ok) return 1;
    }
  return 0;
}

/* the threads: write and check their own pages for as long as `go` */
static volatile int go, bad, rounds;
static unsigned *mine;
static void writer (void *arg, int item)
{
  unsigned *p = mine + item * WP * 1024, n = 0, i, wrong;
  (void) arg;
  do
    {
      for (i = 0; i < WP * 1024; i++) p[i] = i * 2654435761u + n + item;
      for (wrong = i = 0; i < WP * 1024; i++) wrong += p[i] != i * 2654435761u + n + item;
      if (wrong) __sync_fetch_and_add (&bad, wrong);
      n++; __sync_fetch_and_add (&rounds, 1);
    }
  while (go);
}

static int timed (const char *what)
{
  const char *e; int t;
  if (!find ()) { fprintf (o, "FAIL: no 8 MB of free pages in a row (%s)\n", what); return -1; }
  t = now (); e = claim (NP, 1, 0); t = now () - t;
  claim (NP, 64, 1);
  if (e) { fprintf (o, "FAIL: %s: %s\n", what, e); return -1; }
  fprintf (o, "%s: %d free pages claimed one by one in %d cs, %d us a page\n", what, NP, t, t * 10000 / NP); fflush (o);
  return t;
}

int main (int argc, char **argv)
{
  _kernel_swi_regs r; _kernel_oserror *e; mwcj_job *j; const char *s; unsigned spare = 0;
  int size, k, i, fail = 1, moved = 0, left, r0; static int m[WP * NT * 3];
  o = argc > 1 ? fopen (argv[1], "w") : stdout;
  if (!o) return 1;
  if (argc > 2) { log_name = argv[1]; last = atoi (argv[2]); }
  size = slot (&spare);
  fprintf (o, "%d worker cores, slot %d MB, %u MB free\n", mwcj_cores (), size >> 20, spare >> 20); fflush (o);
  if (stage (1)) { fail = 0; goto out; }
  if (mwcj_cores () < 3 || size < 0 || spare < 128u << 20) { fprintf (o, "FAIL: 3 worker cores and 128 MB free are needed\n"); goto out; }
  mine = malloc (WP * NT * 4096 + 4096); if (!mine) goto out;
  mine = (unsigned *) (((unsigned) mine + 4095) & ~4095u);
  atexit (gone); signal (SIGINT, stopped);
  memset (&r, 0, sizeof r);
  r.r[0] = 0; r.r[1] = -1; r.r[3] = -1; r.r[4] = 1 << 20 | 1 << 8 | 1 << 7 | 2; r.r[5] = NP << 12;
  r.r[6] = (int) dahandler; r.r[8] = (int) "GrowMove"; r.r[9] = NP;
  if ((e = _kernel_swi (DA, &r, &r)) != 0) { fprintf (o, "FAIL: %s\n", e->errmess); goto out; }
  area = r.r[1];
  if (stage (2)) { fail = 0; goto out; }

  go = 1; j = mwcj_start (writer, 0, NT, NT);
  if (!j) { fprintf (o, "FAIL: no threads\n"); goto out; }
  for (k = now (); rounds < 10 && now () - k < 500; ) ;	/* (this core does none of it) */
  if (rounds < 10) { fprintf (o, "FAIL: the threads aren't running\n"); goto stop; }
  if (stage (3)) { fail = 0; goto stop; }
  if (timed ("the slot as it was") < 0) goto stop;
  if (stage (4)) { fail = 0; goto stop; }
  if (!setslot (size + 0x400000)) { fprintf (o, "FAIL: the slot didn't grow\n"); goto stop; }
  if (timed ("just after the slot grew") < 0) goto stop;
  if (stage (5)) { fail = 0; goto stop; }
  if (!setslot (size)) { fprintf (o, "FAIL: the slot didn't shrink\n"); goto stop; }
  if (timed ("after it shrank again") < 0) goto stop;
  if (stage (6)) { fail = 0; goto stop; }

  fail = 0; r0 = rounds;
  for (k = 0; k < 40; k++)
    {				/* the threads' own pages, asked for by number: each is moved under them */
      if (k == 20 && !setslot (size + 0x400000)) { fprintf (o, "FAIL: the slot didn't grow\n"); fail = 1; break; }
      for (i = 0; i < WP * NT; i++) { m[i * 3] = 0; m[i * 3 + 1] = (int) mine + i * 4096; m[i * 3 + 2] = 0; }
      r.r[0] = 1 << 9 | 1 << 11; r.r[1] = (int) m; r.r[2] = WP * NT;
      if (_kernel_swi (0x68, &r, &r)) { fail = 1; break; }
      for (i = 0; i < WP * NT; i++)
	{
	  int one[3] = { i, m[i * 3], 0 };
	  r.r[0] = 21; r.r[1] = area; r.r[2] = (int) one; r.r[3] = 1;
	  if ((e = _kernel_swi (DA, &r, &r)) != 0) { fprintf (o, "FAIL: moving: %s\n", e->errmess); fail = 1; break; }
	  moved++;
	}
      if ((s = claim (WP * NT, 64, 1)) != 0) { fprintf (o, "FAIL: giving back: %s\n", s); fail = 1; }
      if (fail) break;
      if (k == 0) stage (8);	/* the first pass done */
      if (k == 20) stage (9);	/* the first after the slot grew */
    }
  stage (7);
  if (rounds - r0 < 10) { fprintf (o, "FAIL: the threads didn't go on\n"); fail = 1; }
stop:
  go = 0; k = now ();
  while ((left = mwcj_poll (j, 1)) > 0 && now () - k < 1000) ;
  mwcj_end (j);
  fprintf (o, "%d of the threads' own pages moved as they wrote to them: %d rounds, %d words wrong%s\n", moved, rounds, bad, left ? ", A THREAD STOPPED" : "");
  if (bad || left) fail = 1;
out:
  gone ();
  fprintf (o, "%s\n", fail ? "FAIL" : "PASS");
  if (o != stdout) fclose (o);
  return fail;
}
