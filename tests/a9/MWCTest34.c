/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
#define _GNU_SOURCE
/* MWCTest34: core 0's VFP/NEON (d0-d31), r4-r11 and the stack below sp
   kept while threads on the MWC worker cores make SWIs that core 0 serves.
   UnixLib program (VFP context made by UnixLib, as for 0 A.D.).
   mwcvfp [rounds] [calls per thread] [threads] [scrap file for the threads to read, or -] [results file] */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <math.h>
#include <pthread.h>
#include <time.h>
#include <kernel.h>
#include <swis.h>
#include <stdarg.h>
static FILE *res;
static void out (const char *fmt, ...)
{
  va_list a; va_start (a, fmt); vprintf (fmt, a); va_end (a);
  if (res) { va_start (a, fmt); vfprintf (res, fmt, a); va_end (a); fflush (res); }
}

struct blk { volatile uint32_t left, bad, lastbad, spchecks, spbad, sp, pad[2];
             uint32_t r[8]; uint64_t d[32]; };
extern void c0loop (struct blk *);

static int calls = 100000;
static const char *scrap;
struct th { int id; volatile int done, swis, vbad; double sum; };

static void *worker (void *p)
{
  struct th *t = p;
  double acc = 0, x = t->id + 1.5;
  for (int i = 0; i < calls; i++)
    {
      _kernel_swi_regs r;
      _kernel_swi (OS_ReadMonotonicTime, &r, &r);
      t->swis++;
      /* the worker's own VFP: must survive its SWIs being sent to core 0 */
      double before = x * 1.0000001;
      if (scrap && (i & 7) == 0)
        {
          FILE *f = fopen (scrap, "rb");
          if (f) { char b[64]; fread (b, 1, sizeof b, f); fclose (f); }
        }
      if (before != x * 1.0000001)
        t->vbad++;
      acc += sqrt (x + i);
    }
  t->sum = acc;
  t->done = 1;
  return 0;
}

int main (int argc, char **argv)
{
  uint32_t rounds = argc > 1 ? strtoul (argv[1], 0, 0) : 200000000;
  if (argc > 2) calls = atoi (argv[2]);
  int nt = argc > 3 ? atoi (argv[3]) : 6;
  scrap = argc > 4 && argv[4][0] != '-' ? argv[4] : 0;
  res = argc > 5 ? fopen (argv[5], "w") : 0;
  FILE *f = scrap ? fopen (scrap, "wb") : 0;
  if (f) { fputs ("MWCTest34 scrap file for the threads' reads\n", f); fclose (f); }
  pthread_mwc_default_np (1);
  static struct blk b;
  memset (&b, 0, sizeof b);
  b.left = rounds;
  for (int i = 0; i < 8; i++) b.r[i] = 0xA5000000u + (i + 4) * 0x10101;
  for (int i = 0; i < 32; i++) b.d[i] = 0x3FF0000000000000ull ^ ((uint64_t) (i + 1) * 0x0101010101ull) ^ ((uint64_t) i << 40);
  pthread_t h[16];
  struct th t[16];
  memset (t, 0, sizeof t);
  clock_t c0 = clock ();
  for (int i = 0; i < nt; i++)
    { t[i].id = i; pthread_create (&h[i], 0, worker, &t[i]); }
  c0loop (&b);
  clock_t c1 = clock ();
  int during = 0;
  for (int i = 0; i < nt; i++) during += t[i].swis;
  int bad = 0;
  for (int i = 0; i < nt; i++)
    {
      pthread_join (h[i], 0);
      double s = 0, x = i + 1.5;
      for (int k = 0; k < calls; k++) s += sqrt (x + k);
      int sb = s != t[i].sum;
      out ("thread %d: SWIs %d, VFP wrong %d, sum %s\n", i + 1, t[i].swis, t[i].vbad, sb ? "WRONG" : "right");
      if (sb || t[i].vbad || t[i].swis != calls) bad++;
    }
  out ("core 0: %lu rounds in %ld cs, threads' SWIs meanwhile %d; registers wrong %lu (last %lu); below-sp checks %lu, words changed %lu\n",
          (unsigned long) rounds, (long) (c1 - c0), during, (unsigned long) b.bad, (unsigned long) b.lastbad,
          (unsigned long) b.spchecks, (unsigned long) b.spbad);
  if (b.bad) bad++;
  if (b.left) bad++;
  if (scrap) remove (scrap);
  out (bad ? "FAIL: %d wrong\n" : "PASS%.0d: core 0's d0-d31, r4-r11 kept while threads' SWIs were served\n", bad);
  if (res) fclose (res);
  _kernel_setenv ("MWC$Test34Res", bad ? "FAIL" : "PASS");
  return bad != 0;
}
