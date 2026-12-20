/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
/* MWCTest35: registers of UnixLib threads on core 0, switched by UnixLib's
   ticker, while MWC threads on the workers make SWIs that core 0 serves
   (0 A.D.'s mix). Each core-0 thread holds its own values in r1-r12 and lr
   and checks them every round; a wrong one is reported with the value
   seen and which register's value it was.
   t35 [seconds] [core-0 threads] [MWC threads] [scrap file or -] [results]
       [1: a core-0 thread making GPU-wait UpCalls] */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <stdarg.h>
#include <pthread.h>
#include <time.h>
#include <kernel.h>
#include <swis.h>

struct blk { volatile uint32_t left, bad, lastbad, seen, expect, done, other, pad;
             uint32_t r[12]; uint32_t lr; uint32_t pad2[3]; };
extern void c0chk (struct blk *);

static FILE *res;
static void out (const char *fmt, ...)
{
  va_list a; va_start (a, fmt); vprintf (fmt, a); va_end (a);
  if (res) { va_start (a, fmt); vfprintf (res, fmt, a); va_end (a); fflush (res); }
}

static volatile int stop;
static volatile int pollword;
static volatile unsigned upcalls, upclaimed;
static const char *scrap;
struct wk { volatile unsigned swis; };

static void *worker (void *p)
{
  struct wk *w = p;
  unsigned i = 0;
  while (!stop)
    {
      _kernel_swi_regs r;
      _kernel_swi (OS_ReadMonotonicTime, &r, &r);
      w->swis++;
      pollword = 1;
      if (scrap && (++i & 15) == 0)
        {
          FILE *f = fopen (scrap, "rb");
          if (f) { char b[64]; fread (b, 1, sizeof b, f); fclose (f); }
        }
    }
  return 0;
}

#define CHUNK 2000000
static struct blk blks[8];
static unsigned total_bad[8], total_rounds[8];
static uint32_t lastseen[8], lastexp[8], lastreg[8];

static void *c0thread (void *p)
{
  int k = (int) (intptr_t) p;
  struct blk *b = &blks[k];
  for (int i = 0; i < 12; i++)
    b->r[i] = 0x10000000u * (k + 1) + 0x01010101u * (i + 1);
  b->lr = 0x0E000000u + k * 0x1000 + 0xEE;
  while (!stop)
    {
      b->left = CHUNK; b->done = 0; b->bad = 0;
      c0chk (b);
      total_rounds[k] += b->done;
      if (b->bad)
        { total_bad[k] += b->bad; lastseen[k] = b->seen; lastexp[k] = b->expect; lastreg[k] = b->lastbad; }
      sched_yield ();
    }
  return 0;
}

/* a core-0 thread making V3DRender-style GPU waits (OS_UpCall 6, r1 = a
   poll word, r2 = "V3DR"), as Mesa's on the ARMX6/Pi do: MWC serves the
   threads' SWIs inside them, and UnixLib may switch threads there */
static void *gpuwait (void *p)
{
  (void) p;
  while (!stop)
    {
      pollword = 0;
      _kernel_swi_regs r;
      r.r[0] = 6; r.r[1] = (int) &pollword; r.r[2] = 0x52443356;
      _kernel_swi (0x33 /* OS_UpCall */, &r, &r);
      upcalls++;
      if (r.r[0] == 0) upclaimed++;
    }
  return 0;
}

static const char *which (uint32_t v)
{
  static char s[64];
  for (int k = 0; k < 8; k++)
    {
      for (int i = 0; i < 12; i++)
        if (blks[k].r[i] == v && v) { sprintf (s, "core-0 thread %d's r%d", k, i + 1); return s; }
      if (blks[k].lr == v && v) { sprintf (s, "core-0 thread %d's lr", k); return s; }
    }
  return "no register's pattern";
}

int main (int argc, char **argv)
{
  int secs = argc > 1 ? atoi (argv[1]) : 60;
  int n0 = argc > 2 ? atoi (argv[2]) : 3;
  int nw = argc > 3 ? atoi (argv[3]) : 6;
  scrap = argc > 4 && argv[4][0] != '-' ? argv[4] : 0;
  res = argc > 5 ? fopen (argv[5], "w") : 0;
  int gw = argc > 6 ? atoi (argv[6]) : 0;
  pthread_t hg;
  if (n0 < 1) n0 = 1;
  if (n0 > 8) n0 = 8;
  if (nw > 16) nw = 16;
  if (scrap) { FILE *f = fopen (scrap, "wb"); if (f) { fputs ("MWCTest35 scrap\n", f); fclose (f); } }
  out ("MWCTest35: %d core-0 threads (main + %d)%s, %d MWC threads, %d s\n", n0, n0 - 1, gw ? " + a GPU-wait one" : "", nw, secs);
  pthread_t hw[16], h0[8];
  struct wk w[16];
  memset (w, 0, sizeof w);
  pthread_attr_t aw, a0;
  pthread_attr_init (&aw); pthread_attr_setmwc_np (&aw, 1);
  pthread_attr_init (&a0); pthread_attr_setmwc_np (&a0, 0);
  for (int i = 0; i < nw; i++) pthread_create (&hw[i], &aw, worker, &w[i]);
  for (int k = 1; k < n0; k++) pthread_create (&h0[k], &a0, c0thread, (void *) (intptr_t) k);
  if (gw) pthread_create (&hg, &a0, gpuwait, 0);
  time_t t0 = time (0);
  /* the main thread checks too, and watches the clock between chunks */
  struct blk *b = &blks[0];
  for (int i = 0; i < 12; i++) b->r[i] = 0x10000000u + 0x01010101u * (i + 1);
  b->lr = 0x0E0000EEu;
  while (time (0) - t0 < secs)
    {
      b->left = CHUNK; b->done = 0; b->bad = 0;
      c0chk (b);
      total_rounds[0] += b->done;
      if (b->bad)
        { total_bad[0] += b->bad; lastseen[0] = b->seen; lastexp[0] = b->expect; lastreg[0] = b->lastbad; }
    }
  stop = 1;
  for (int k = 1; k < n0; k++) pthread_join (h0[k], 0);
  if (gw) pthread_join (hg, 0);
  unsigned swis = 0;
  for (int i = 0; i < nw; i++) { pthread_join (hw[i], 0); swis += w[i].swis; }
  int bad = 0;
  for (int k = 0; k < n0; k++)
    {
      out ("core-0 thread %d: %u rounds, %u wrong", k, total_rounds[k], total_bad[k]);
      if (total_bad[k])
        out (" (last: r%u was &%08X, should be &%08X; &%08X is %s)", lastreg[k], lastseen[k], lastexp[k], lastseen[k], which (lastseen[k]));
      out ("\n");
      if (total_bad[k] || !total_rounds[k]) bad++;
    }
  out ("MWC threads' SWIs: %u (%u a second)\n", swis, swis / (secs ? secs : 1));
  if (gw) out ("GPU-wait UpCalls: %u (%u claimed)\n", upcalls, upclaimed);
  if (scrap) remove (scrap);
  out (bad ? "FAIL: %d wrong\n" : "PASS%.0d: core-0 threads' registers kept with UnixLib switching them and MWC threads' SWIs served\n", bad);
  if (res) fclose (res);
  _kernel_setenv ("MWC$Test35Res", bad ? "FAIL" : "PASS");
  return bad != 0;
}
