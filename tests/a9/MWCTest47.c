/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
/* MWCTest47: MWC 1.17's thread priorities (MWC_SetPriority, level 16).
   More busy threads than worker cores: NH at priority +1, NN at 0, NL at -1,
   all on the workers. Each counts loop passes for the test's length. The
   high threads must get most of the time, the normal ones more than the low
   ones, and every thread must make progress (no starvation). Then the
   priorities are read back, a bad one must be refused, and a priority
   change made from core 0 (by handle) must take.
   t47 [seconds] [results] */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <stdarg.h>
#include <pthread.h>
#include <kernel.h>
#include <swis.h>

#define SWI_INFO   0x5B140
#define SWI_SETPRI 0x5B15C
#define NH 3
#define NN 3
#define NL 3
#define NT (NH + NN + NL)
static FILE *res;
static void out (const char *fmt, ...)
{
  va_list a; va_start (a, fmt); vprintf (fmt, a); va_end (a);
  if (res) { va_start (a, fmt); vfprintf (res, fmt, a); va_end (a); fflush (res); }
}
static volatile int go, stop, phase;
static volatile unsigned long long passes[2][NT];
static volatile int prio_set[NT], prio_err[NT], prio_read[NT];

static int setpri (int handle, int p, int *old)
{
  /* the SWI straight from here (X form), so nothing in between changes r1 */
  register int r0 __asm__ ("r0") = handle;
  register int r1 __asm__ ("r1") = p;
  int v;
  __asm__ volatile ("svc %3\n\tmovvs %2, #1\n\tmovvc %2, #0"
                    : "+r" (r0), "+r" (r1), "=r" (v)
                    : "i" (SWI_SETPRI | 0x20000) : "lr", "cc", "memory");
  if (v) return -1;
  if (old) *old = r0;
  return 0;
}
static int want (int t) { return t < NH ? 1 : t < NH + NN ? 0 : -1; }

static void *worker (void *p)
{
  int t = (int) (intptr_t) p, old;
  prio_err[t] = setpri (0, want (t), &old);     /* 0: this thread */
  int now;
  if (setpri (0, (int) 0x80000000, &now) == 0) prio_read[t] = now; else prio_read[t] = 999;
  __sync_synchronize ();
  prio_set[t] = 1;
  while (!go) ;
  volatile unsigned x = t;
  while (!stop && !(phase == 1 && t < NH))
    {
      for (int i = 0; i < 1000; i++) x = x * 1664525u + 1013904223u;
      passes[phase][t]++;
    }
  return NULL;
}

int main (int argc, char **argv)
{
  int secs = argc > 1 ? atoi (argv[1]) : 10;
  if (argc > 2) res = fopen (argv[2], "w");
  _kernel_swi_regs r;
  if (_kernel_swi (SWI_INFO, &r, &r)) { out ("MWCTest47: MWC isn't loaded\nFAIL\n"); return 1; }
  out ("MWCTest47: 2 x %d s, %d threads (%d at +1, %d at 0, %d at -1) on the worker cores; MWC level %d\n",
       secs, NT, NH, NN, NL, r.r[8]);
  int fail = 0;
  if (r.r[8] < 16) { out ("  MWC is below level 16: no priorities\nFAIL\n"); return 1; }
  pthread_t th[NT];
  pthread_attr_t aw;
  pthread_attr_init (&aw); pthread_attr_setmwc_np (&aw, 1);
  for (int t = 0; t < NT; t++)
    pthread_create (&th[t], &aw, worker, (void *) (intptr_t) t);
  for (int t = 0; t < NT; t++) while (!prio_set[t]) ;
  for (int t = 0; t < NT; t++)
    if (prio_err[t] || prio_read[t] != want (t))
      { out ("  thread %d: set %s, reads %d (want %d)\n", t, prio_err[t] ? "refused" : "ok", prio_read[t], want (t)); fail = 1; }
  clock_t c0 = clock ();
  go = 1;
  while (clock () - c0 < (clock_t) secs * CLOCKS_PER_SEC) ;
  phase = 1;                                   /* the high threads leave */
  for (int t = 0; t < NH; t++) pthread_join (th[t], NULL);
  c0 = clock ();
  while (clock () - c0 < (clock_t) secs * CLOCKS_PER_SEC) ;
  stop = 1;
  for (int t = NH; t < NT; t++) pthread_join (th[t], NULL);
  for (int ph = 0; ph < 2; ph++)
    {
      unsigned long long sum[3] = { 0, 0, 0 }, mn[3] = { ~0ull, ~0ull, ~0ull };
      out ("  phase %d (%s):", ph + 1, ph ? "normal and low" : "all nine");
      for (int t = ph ? NH : 0; t < NT; t++)
        {
          int g = t < NH ? 0 : t < NH + NN ? 1 : 2;
          sum[g] += passes[ph][t];
          if (passes[ph][t] < mn[g]) mn[g] = passes[ph][t];
          out (" %+d:%llu", want (t), passes[ph][t]);
        }
      unsigned long long all = sum[0] + sum[1] + sum[2];
      out ("\n    share: high %.1f%%, normal %.1f%%, low %.1f%%\n",
           100.0 * sum[0] / all, 100.0 * sum[1] / all, 100.0 * sum[2] / all);
      if (ph == 0)
        {
          if (!(sum[0] > (sum[1] + sum[2]) * 2)) { out ("  phase 1: the high threads didn't get most of the time\n"); fail = 1; }
          if (mn[1] == 0 || mn[2] == 0) { out ("  phase 1: a thread starved\n"); fail = 1; }
        }
      else
        {
          if (!(sum[1] > sum[2] * 2)) { out ("  phase 2: the normal threads didn't get most of the time\n"); fail = 1; }
          if (mn[2] == 0) { out ("  phase 2: a low thread starved\n"); fail = 1; }
        }
    }
  /* a bad priority is refused */
  int old;
  if (setpri (0, 99, &old) == 0) { out ("  priority 99 wasn't refused\n"); fail = 1; }
  out ("%s\n", fail ? "FAIL" : "PASS");
  if (res) fclose (res);
  return fail;
}
