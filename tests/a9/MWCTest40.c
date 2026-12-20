/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
#define _GNU_SOURCE
/* MWCTest40: 0 A.D.'s question (16 Dec): core 0 reads the counter (MRRC
   CNTVCT: on the ARMx6 an undefined-instruction trap emulated by MWC) and
   uses VFP between reads, holding r2-r11, the flags and d0, while MWC
   threads make forwarded SWIs (doorbells) and VFP of their own. Run it
   single-tasking (not in a TaskWindow) as 0 A.D. runs.
   t40 [seconds] [threads] [results] */
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <stdarg.h>
#include <pthread.h>
#include <time.h>
#include <kernel.h>
#include <swis.h>

struct blk { volatile uint32_t left, bad, which, seen, expect, done, flags, lo, hi;
             uint32_t r[10]; uint32_t d0[2]; };
extern void c0cnt (struct blk *);
static struct blk b;
static FILE *res;
static void out (const char *fmt, ...)
{
  va_list a; va_start (a, fmt); vprintf (fmt, a); va_end (a);
  if (res) { va_start (a, fmt); vfprintf (res, fmt, a); va_end (a); fflush (res); }
}
static volatile int stop;
static volatile unsigned wswis[8];
static volatile double wsum[8];
static void *worker (void *p)
{
  int k = (int) (intptr_t) p;
  double x = 1.0;
  while (!stop)
    {
      for (int i = 0; i < 20; i++)
        {
          _kernel_swi_regs r;
          _kernel_swi (OS_ReadMonotonicTime, &r, &r);
          wswis[k]++;
        }
      for (int i = 0; i < 1000; i++) x = x * 1.0000001 + 0.5;
      struct timespec ts = { 0, 200000 };
      nanosleep (&ts, 0);
    }
  wsum[k] = x;
  return 0;
}
static const uint32_t fpat[4] = { 0x50000000u, 0xA0000000u, 0xF0000000u, 0x30000000u };
int main (int argc, char **argv)
{
  int secs = argc > 1 ? atoi (argv[1]) : 60;
  int nw = argc > 2 ? atoi (argv[2]) : 3;
  res = argc > 3 && argv[3][0] != '-' ? fopen (argv[3], "w") : 0;
  if (nw < 0) nw = 0;
  if (nw > 8) nw = 8;
  out ("MWCTest40: core 0 reads the counter (MRRC) and uses VFP, holding r2-r11, flags and d0; %d MWC threads making SWIs; %d s\n", nw, secs);
  for (int i = 0; i < 10; i++) b.r[i] = 0xB0000000u + 0x01010101u * (i + 2);
  b.d0[0] = 0x12345678u; b.d0[1] = 0x3FF23456u;
  pthread_t h[8]; pthread_attr_t aw;
  pthread_attr_init (&aw); pthread_attr_setmwc_np (&aw, 1);
  for (int i = 0; i < nw; i++) pthread_create (&h[i], &aw, worker, (void *) (intptr_t) i);
  unsigned long long rounds = 0, bad = 0; uint32_t lw = 0, ls = 0, le = 0;
  time_t t0 = time (0); int f = 0;
  while (time (0) - t0 < secs)
    {
      b.flags = fpat[f++ & 3]; b.left = 200000; b.done = 0; b.bad = 0;
      c0cnt (&b);
      rounds += b.done;
      if (b.bad) { bad += b.bad; lw = b.which; ls = b.seen; le = b.expect; }
    }
  stop = 1;
  unsigned ws = 0;
  for (int i = 0; i < nw; i++) { pthread_join (h[i], 0); ws += wswis[i]; }
  out ("core 0: %llu counter reads, %llu wrong", rounds, bad);
  if (bad) out (" (last: %s%u &%08X, should be &%08X)", lw == 0 ? "flags" : lw == 12 ? "d0" : "r", (lw && lw != 12) ? lw : 0, ls, le);
  out ("; workers' SWIs %u\n", ws);
  int fail = bad || !rounds || (nw && !ws);
  out (fail ? "FAIL\n" : "PASS: registers, flags and d0 kept through counter reads and VFP on core 0\n");
  if (res) fclose (res);
  _kernel_setenv ("MWC$Test40Res", fail ? "FAIL" : "PASS");
  return fail;
}
