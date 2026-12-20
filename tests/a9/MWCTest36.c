/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
/* MWCTest36: 0 A.D.'s frame pattern (b88: and core 0's condition flags). The main thread (core 0) hands jobs
   to a pool of MWC threads every "frame" through a mutex and condition
   variables (futex wakes and waits between core 0 and the workers), checks
   its own r1-r12 and lr in a loop while they work, then waits for them.
   The pool threads do SWIs (counter reads, file reads) for each job. Extra
   UnixLib threads on core 0 also check their registers, and a core-0
   thread can make V3DRender-style GPU-wait UpCalls.
   t36 [seconds] [pool threads] [core-0 threads] [scrap|-] [results] [gpu 0/1] [rounds a frame] */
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
/* (b88) the condition flags too: core 0 sets N, Z, C and V to a known
   pattern, runs 48 instructions that don't touch them, reads them back */
struct fblk { volatile uint32_t left, bad, seen, expect, done; uint32_t pat[5]; };
extern void c0flag (struct fblk *);
static struct fblk fb = { 0, 0, 0, 0, 0, { 0x50000000u, 0xA0000000u, 0xF0000000u, 0x30000000u, 0x00000000u } };
static unsigned fbad, frounds;
static uint32_t fseen, fexp;

static FILE *res;
static void out (const char *fmt, ...)
{
  va_list a; va_start (a, fmt); vprintf (fmt, a); va_end (a);
  if (res) { va_start (a, fmt); vfprintf (res, fmt, a); va_end (a); fflush (res); }
}

static volatile int stop;
static const char *scrap;
static volatile int pollword;
static volatile unsigned upcalls, upclaimed;

/* the pool */
static pthread_mutex_t mx = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t cjob = PTHREAD_COND_INITIALIZER, cdone = PTHREAD_COND_INITIALIZER;
static int frame, jobs_left, np;
static unsigned pool_swis, pool_jobs, frames;

static void *pool (void *p)
{
  (void) p;
  int seen = 0;
  for (;;)
    {
      pthread_mutex_lock (&mx);
      while (frame == seen && !stop)
        pthread_cond_wait (&cjob, &mx);
      if (stop) { pthread_mutex_unlock (&mx); break; }
      seen = frame;
      pthread_mutex_unlock (&mx);
      /* the job: some SWIs, a file read now and then */
      unsigned n = 0;
      for (int i = 0; i < 40; i++)
        {
          _kernel_swi_regs r;
          _kernel_swi (OS_ReadMonotonicTime, &r, &r);
          n++;
          pollword = 1;
        }
      if (scrap)
        {
          FILE *f = fopen (scrap, "rb");
          if (f) { char b[64]; fread (b, 1, sizeof b, f); fclose (f); }
        }
      pthread_mutex_lock (&mx);
      pool_swis += n; pool_jobs++;
      if (--jobs_left == 0)
        pthread_cond_signal (&cdone);
      pthread_mutex_unlock (&mx);
    }
  return 0;
}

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

#define CHUNK 2000000
static struct blk blks[8];
static unsigned total_bad[8], total_rounds[8];
static uint32_t lastseen[8], lastexp[8], lastreg[8];

static void note (int k, struct blk *b)
{
  total_rounds[k] += b->done;
  if (b->bad)
    { total_bad[k] += b->bad; lastseen[k] = b->seen; lastexp[k] = b->expect; lastreg[k] = b->lastbad; }
}

static void setpat (int k)
{
  for (int i = 0; i < 12; i++)
    blks[k].r[i] = 0x10000000u * (k + 1) + 0x01010101u * (i + 1);
  blks[k].lr = 0x0E000000u + k * 0x1000 + 0xEE;
}

static void *c0thread (void *p)
{
  int k = (int) (intptr_t) p;
  struct blk *b = &blks[k];
  setpat (k);
  while (!stop)
    {
      b->left = CHUNK; b->done = 0; b->bad = 0;
      c0chk (b);
      note (k, b);
      sched_yield ();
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
  np = argc > 2 ? atoi (argv[2]) : 3;
  int n0 = argc > 3 ? atoi (argv[3]) : 2;
  scrap = argc > 4 && argv[4][0] != '-' ? argv[4] : 0;
  res = argc > 5 ? fopen (argv[5], "w") : 0;
  int gw = argc > 6 ? atoi (argv[6]) : 0;
  int per = argc > 7 ? atoi (argv[7]) : 300000;
  if (np < 1) np = 1;
  if (np > 16) np = 16;
  if (n0 < 1) n0 = 1;
  if (n0 > 8) n0 = 8;
  if (scrap) { FILE *f = fopen (scrap, "wb"); if (f) { fputs ("MWCTest36 scrap\n", f); fclose (f); } }
  out ("MWCTest36: %d pool threads on MWC, main + %d core-0 threads%s, %d rounds a frame, %d s\n",
       np, n0 - 1, gw ? " + a GPU-wait one" : "", per, secs);
  pthread_t hp[16], h0[8], hg;
  pthread_attr_t aw, a0;
  pthread_attr_init (&aw); pthread_attr_setmwc_np (&aw, 1);
  pthread_attr_init (&a0); pthread_attr_setmwc_np (&a0, 0);
  for (int i = 0; i < np; i++) pthread_create (&hp[i], &aw, pool, 0);
  for (int k = 1; k < n0; k++) pthread_create (&h0[k], &a0, c0thread, (void *) (intptr_t) k);
  if (gw) pthread_create (&hg, &a0, gpuwait, 0);
  setpat (0);
  struct blk *b = &blks[0];
  time_t t0 = time (0);
  while (time (0) - t0 < secs)
    {
      /* a frame: hand out the jobs, work meanwhile, wait for them */
      pthread_mutex_lock (&mx);
      jobs_left = np;
      frame++;
      pthread_cond_broadcast (&cjob);
      pthread_mutex_unlock (&mx);
      b->left = per; b->done = 0; b->bad = 0;
      c0chk (b);
      note (0, b);
      fb.left = per / 4; fb.done = 0; fb.bad = 0;
      c0flag (&fb);
      frounds += fb.done;
      if (fb.bad) { fbad += fb.bad; fseen = fb.seen; fexp = fb.expect; }
      pthread_mutex_lock (&mx);
      while (jobs_left > 0)
        pthread_cond_wait (&cdone, &mx);
      pthread_mutex_unlock (&mx);
      frames++;
    }
  pthread_mutex_lock (&mx);
  stop = 1;
  pthread_cond_broadcast (&cjob);
  pthread_mutex_unlock (&mx);
  for (int i = 0; i < np; i++) pthread_join (hp[i], 0);
  for (int k = 1; k < n0; k++) pthread_join (h0[k], 0);
  if (gw) pthread_join (hg, 0);
  int bad = 0;
  for (int k = 0; k < n0; k++)
    {
      out ("core-0 thread %d: %u rounds, %u wrong", k, total_rounds[k], total_bad[k]);
      if (total_bad[k])
        out (" (last: r%u was &%08X, should be &%08X; &%08X is %s)", lastreg[k], lastseen[k], lastexp[k], lastseen[k], which (lastseen[k]));
      out ("\n");
      if (total_bad[k] || !total_rounds[k]) bad++;
    }
  out ("core 0's flags (NZCV): %u rounds, %u wrong", frounds, fbad);
  if (fbad) out (" (last: &%08X, should be &%08X)", fseen, fexp);
  out ("\n");
  if (fbad || !frounds) bad++;
  out ("frames %u (%u a second), pool jobs %u, pool SWIs %u\n", frames, frames / (secs ? secs : 1), pool_jobs, pool_swis);
  if (pool_jobs != frames * (unsigned) np) { out ("pool jobs should be %u\n", frames * np); bad++; }
  if (gw) out ("GPU-wait UpCalls: %u (%u claimed)\n", upcalls, upclaimed);
  if (scrap) remove (scrap);
  out (bad ? "FAIL: %d wrong\n" : "PASS%.0d: registers kept through frames of pool jobs (futex waits/wakes), UnixLib switches and served SWIs\n", bad);
  if (res) fclose (res);
  _kernel_setenv ("MWC$Test36Res", bad ? "FAIL" : "PASS");
  return bad != 0;
}
