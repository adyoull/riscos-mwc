/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
/* MWCTest46: MWC build 107's narrowed page-move hold, and
   OS_ReadMonotonicTime answered on the worker cores.
   MWC threads keep rewriting and checking small buffers in this program's
   application slot (static, so in the slot and in its private table) while
   core 0 moves those very pages: a physical memory pool dynamic area claims
   each buffer page by its page number (OS_DynamicArea 21), which makes the
   kernel copy it to a replacement page between Service_PagesUnsafe and
   Service_PagesSafe. Releasing it puts that page in the free pool; claiming
   it again by number moves a page that no private table maps. A write lost
   in a copy shows as a word that doesn't hold the value just written: a
   page moved under a running thread.
   Workers also read OS_ReadMonotonicTime every sweep: it must never go
   backwards, and never be ahead of core 0's.
   t46 [seconds] [threads] [results] */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <stdarg.h>
#include <pthread.h>
#include <kernel.h>
#include <swis.h>

#define NT 3
#define PAGES 4
#define WPP 1024
static uint32_t buf[NT][PAGES][WPP] __attribute__ ((aligned (4096)));
static FILE *res;
static void out (const char *fmt, ...)
{
  va_list a; va_start (a, fmt); vprintf (fmt, a); va_end (a);
  if (res) { va_start (a, fmt); vfprintf (res, fmt, a); va_end (a); fflush (res); }
}
static volatile int stop;
static volatile unsigned long long sweeps[NT], bad[NT], back[NT];
static volatile unsigned maxmono[NT];
static unsigned firstbad[NT][10];
static volatile unsigned phase, cyc;      /* core 0: which step of which cycle */

static unsigned long long cnt (void)        /* MWC_ReadCounter: the worker's own */
{
  _kernel_swi_regs r;
  _kernel_swi (0x5B14E, &r, &r);
  return ((unsigned long long) (unsigned) r.r[1] << 32) | (unsigned) r.r[0];
}
static unsigned mono (void)
{
  _kernel_swi_regs r;
  _kernel_swi (OS_ReadMonotonicTime, &r, &r);
  return (unsigned) r.r[0];
}

static void *worker (void *p)
{
  int t = (int) (intptr_t) p;
  uint32_t gen = 1 + t * 0x01000000u;
  unsigned last = mono ();
  while (!stop)
    {
      unsigned long long c0 = (sweeps[t] & 255) ? 0 : cnt ();
      for (int pg = 0; pg < PAGES; pg++)
        for (int i = 0; i < WPP; i++)
          buf[t][pg][i] = gen ^ (uint32_t) (pg * WPP + i);
      unsigned long long c1 = c0 ? cnt () : 0;
      for (int pg = 0; pg < PAGES; pg++)
        for (int i = 0; i < WPP; i++)
          if (buf[t][pg][i] != (gen ^ (uint32_t) (pg * WPP + i)))
            {
              if (!bad[t])
                {
                  firstbad[t][0] = pg; firstbad[t][1] = i; firstbad[t][2] = buf[t][pg][i] ^ gen;
                  firstbad[t][3] = cyc; firstbad[t][4] = phase;
                  firstbad[t][5] = buf[t][pg][i];
                  int blk[3] = { 0, (int) &buf[t][pg][0], 0 };   /* core 0's view of the page */
                  _kernel_swi_regs q;
                  q.r[0] = (1 << 9) | (1 << 11) | (1 << 13); q.r[1] = (int) blk; q.r[2] = 1;
                  firstbad[t][6] = _kernel_swi (OS_Memory, &q, &q) ? 0xFFFFFFFF : blk[0];
                  firstbad[t][7] = blk[2];
                  firstbad[t][8] = (unsigned) (c1 - c0);          /* write pass, counter ticks */
                  firstbad[t][9] = (unsigned) (cnt () - c1);      /* write end to now */
                }
              bad[t]++;
            }
      gen++;
      if (sweeps[t] & 255) { sweeps[t]++; continue; }   /* time read 1 in 256: fair to forwarding builds */
      unsigned now = mono ();
      if ((int) (now - last) < 0) back[t]++;
      last = now;
      maxmono[t] = now;
      sweeps[t]++;
    }
  return 0;
}

/* The pool's area handler: every reason allowed (V clear). The kernel
   uses its own handler for a claim by page number. */
extern void dahandler (void);
__asm__ (".global dahandler\ndahandler: cmp r0, r0\n mov pc, lr\n");

static int pagenum (void *log)
{
  int blk[3] = { 0, (int) log, 0 };
  _kernel_swi_regs r;
  r.r[0] = (1 << 9) | (1 << 11);          /* logical given, page number wanted */
  r.r[1] = (int) blk; r.r[2] = 1;
  if (_kernel_swi (OS_Memory, &r, &r)) return -1;
  return blk[0];
}

static _kernel_oserror *physop (int area, int pn)
{
  int e[3] = { 0, pn, 0 };                /* PMP index 0, page (-1 release), flags */
  _kernel_swi_regs r;
  r.r[0] = 21; r.r[1] = area; r.r[2] = (int) e; r.r[3] = 1;
  return _kernel_swi (OS_DynamicArea, &r, &r);
}

int main (int argc, char **argv)
{
  int secs = argc > 1 ? atoi (argv[1]) : 30;
  int nt = argc > 2 ? atoi (argv[2]) : NT;
  if (nt < 1 || nt > NT) nt = NT;
  if (argc > 3) res = fopen (argv[3], "w");
  out ("MWCTest46: %d s, %d threads moving their own pages\n", secs, nt);
  { _kernel_swi_regs q; _kernel_swi (0x5B14E, &q, &q); out ("  counter %u Hz\n", (unsigned) q.r[2]); }

  _kernel_swi_regs r;
  r.r[0] = 0; r.r[1] = -1; r.r[2] = 0; r.r[3] = -1;
  r.r[4] = (1 << 20) | (1 << 8) | (1 << 7) | 2; /* PMP, specific pages, not draggable, no user access */
  r.r[5] = 4096; r.r[6] = (int) dahandler; r.r[7] = 0; r.r[8] = (int) "MWCTest46"; r.r[9] = 1;
  _kernel_oserror *er = _kernel_swi (OS_DynamicArea, &r, &r);
  if (er) { out ("can't make the pool: %s\n", er->errmess); return 1; }
  int area = r.r[1];

  pthread_t th[NT];
  pthread_attr_t aw;
  pthread_attr_init (&aw); pthread_attr_setmwc_np (&aw, 1);  /* on the worker cores */
  for (int t = 0; t < nt; t++)
    pthread_create (&th[t], &aw, worker, (void *) (intptr_t) t);

  unsigned start = mono (), cycles = 0, moved = 0, again = 0, errs = 0;
  unsigned long long sw0 = 0;
  char lasterr[64] = "";
  while ((int) (mono () - start) < secs * 100)
    {
      int t = cycles % nt, pg = (cycles / nt) % PAGES;
      cycles++; cyc = cycles; phase = 1;
      int pn = pagenum (&buf[t][pg][0]);
      if (pn < 0) { errs++; continue; }
      er = physop (area, pn);             /* the thread's page: copied away */
      phase = 2;
      if (er) { errs++; strncpy (lasterr, er->errmess, 63); continue; }
      moved++;
      physop (area, -1);                  /* now in the free pool */
      phase = 3;
      if (!physop (area, pn))             /* claimed from the free pool */
        { phase = 4; again++; physop (area, -1); }
      phase = 5;
    }
  for (int t = 0; t < nt; t++) sw0 += sweeps[t];
  stop = 1;
  for (int t = 0; t < nt; t++) pthread_join (th[t], 0);
  unsigned c0 = mono ();
  r.r[0] = 1; r.r[1] = area;
  _kernel_swi (OS_DynamicArea, &r, &r);

  unsigned long long tb = 0, tbk = 0, ts = 0;
  int ahead = 0;
  for (int t = 0; t < nt; t++)
    {
      out ("  thread %d: sweeps %llu, words wrong %llu, time backwards %llu, last time %u\n",
           t, sweeps[t], bad[t], back[t], maxmono[t]);
      if (bad[t])
        out ("    first: page %u word %u, xor %08X, value %08X, at cycle %u step %u; core 0 sees page %u phys %08X; write pass %u ticks, then %u ticks to here\n",
             firstbad[t][0], firstbad[t][1], firstbad[t][2], firstbad[t][5], firstbad[t][3], firstbad[t][4],
             firstbad[t][6], firstbad[t][7], firstbad[t][8], firstbad[t][9]);
      tb += bad[t]; tbk += back[t]; ts += sweeps[t];
      if ((int) (maxmono[t] - c0) > 0) ahead++;
    }
  out ("  core 0: %u cycles, own pages moved %u, free-pool pages moved %u, errors %u%s%s\n",
       cycles, moved, again, errs, lasterr[0] ? ": " : "", lasterr);
  out ("  sweeps while moving %llu; core 0's time at the end %u (threads ahead of it: %d)\n",
       sw0, c0, ahead);
  out ("%s\n", (tb || tbk || ahead || !moved) ? "FAIL" : "PASS");
  if (res) fclose (res);
  return (tb || tbk || ahead) ? 1 : 0;
}
