/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
/* MWCTest39: core 0 first-touches fresh pages of mmap areas (each touch an
   abort that the abort handling maps and completes) while holding a register
   and flag pattern, as Mesa's buffer uploads do in 0 A.D.; meanwhile MWC
   threads mmap, first-touch and munmap areas of their own, and now and then
   start and join a thread (ARMEABISupport stack and memory SWIs, served on
   core 0, and worker faults). Asked for by 0AD (16 Dec).
   t39 [seconds] [worker threads] [results] [area MB] */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <stdarg.h>
#include <pthread.h>
#include <time.h>
#include <sys/mman.h>
#include <kernel.h>
#include <swis.h>

struct blk { volatile uint32_t left, bad, which, seen, expect, done, addr, end, flags;
             uint32_t r[11]; volatile uint32_t variant, fseen; uint32_t d[4]; };
extern void c0touch (struct blk *);
static struct blk b;

static FILE *res;
static void out (const char *fmt, ...)
{
  va_list a; va_start (a, fmt); vprintf (fmt, a); va_end (a);
  if (res) { va_start (a, fmt); vfprintf (res, fmt, a); va_end (a); fflush (res); }
}

static volatile int stop;
static volatile unsigned wpages, wareas, wthreads, wbad, wfail;

static void *tiny (void *p) { return p; }

static void *worker (void *p)
{
  unsigned k = (unsigned) (uintptr_t) p, n = 0;
  while (!stop)
    {
      size_t sz = (256 + (n % 4) * 256) * 1024;
      uint32_t *a = mmap (0, sz, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0);
      if (a == MAP_FAILED) { wfail++; continue; }
      for (size_t i = 0; i < sz / 4; i += 1024) a[i] = (uint32_t) (i ^ k);
      for (size_t i = 0; i < sz / 4; i += 1024) if (a[i] != (uint32_t) (i ^ k)) wbad++;
      wpages += sz / 4096;
      munmap (a, sz);
      wareas++;
      if (++n % 8 == 0)
        {
          pthread_t h; pthread_attr_t at;
          pthread_attr_init (&at); pthread_attr_setmwc_np (&at, 1);
          if (pthread_create (&h, &at, tiny, 0) == 0) { pthread_join (h, 0); wthreads++; }
        }
    }
  return 0;
}

static const uint32_t fpat[4] = { 0x50000000u, 0xA0000000u, 0xF0000000u, 0x30000000u };

int main (int argc, char **argv)
{
  int secs = argc > 1 ? atoi (argv[1]) : 60;
  int nw = argc > 2 ? atoi (argv[2]) : 3;
  res = argc > 3 && argv[3][0] != '-' ? fopen (argv[3], "w") : 0;
  int mb = argc > 4 ? atoi (argv[4]) : 32;
  if (nw < 0) nw = 0;
  if (nw > 8) nw = 8;
  size_t area = (size_t) mb << 20;
  out ("MWCTest39: core 0 first-touches %d MB mmap areas (STR, STRD, STM, VST1) holding r1-r11 and the flags; %d MWC threads mmap/touch/munmap and start threads; %d s\n", mb, nw, secs);
  for (int i = 0; i < 11; i++) b.r[i] = 0xC0000000u + 0x01010101u * (i + 1);
  for (int i = 0; i < 4; i++) b.d[i] = 0xD0D00000u + i;
  pthread_t h[8]; pthread_attr_t aw;
  pthread_attr_init (&aw); pthread_attr_setmwc_np (&aw, 1);
  for (int i = 0; i < nw; i++) pthread_create (&h[i], &aw, worker, (void *) (uintptr_t) (i + 1));
  unsigned areas = 0, pages = 0, membad = 0, bad = 0, fails = 0;
  uint32_t lwhich = 0, lseen = 0, lexp = 0;
  unsigned long long cs0 = 0, cs = 0;
  time_t t0 = time (0);
  int f = 0;
  while (time (0) - t0 < secs)
    {
      uint8_t *a = mmap (0, area, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0);
      if (a == MAP_FAILED) { fails++; continue; }
      b.addr = (uint32_t) a; b.end = (uint32_t) (a + area); b.variant = 0;
      b.flags = fpat[f++ & 3]; b.left = 0xFFFFFFFFu; b.done = 0; b.bad = 0;
      _kernel_swi_regs r; _kernel_swi (OS_ReadMonotonicTime, &r, &r); cs0 = r.r[0];
      c0touch (&b);
      _kernel_swi (OS_ReadMonotonicTime, &r, &r); cs += r.r[0] - cs0;
      if (b.bad) { bad += b.bad; lwhich = b.which; lseen = b.seen; lexp = b.expect; }
      /* what the stores left in each page */
      for (size_t p = 0; p < area / 4096; p++)
        {
          uint32_t *w = (uint32_t *) (a + p * 4096);
          int ok;
          switch (p & 3)
            {
            case 0: ok = w[0] == b.r[2]; break;
            case 1: ok = w[2] == b.r[3] && w[3] == b.r[4]; break;
            case 2: ok = w[0] == b.r[5] && w[1] == b.r[6] && w[2] == b.r[7] && w[3] == b.r[8]; break;
            default: ok = w[0] == b.d[0] && w[1] == b.d[1] && w[2] == b.d[2] && w[3] == b.d[3]; break;
            }
          if (!ok) membad++;
        }
      pages += area / 4096;
      munmap (a, area);
      areas++;
    }
  stop = 1;
  for (int i = 0; i < nw; i++) pthread_join (h[i], 0);
  out ("core 0: %u areas, %u first touches (%.1f us each), %u wrong (registers/flags)", areas, pages,
       pages ? cs * 10000.0 / pages : 0.0, bad);
  if (bad) out (" (last: %s%u was &%08X, should be &%08X)", lwhich ? "r" : "flags", lwhich ? lwhich : 0, lseen, lexp);
  out (", %u pages with the wrong stored data, %u mmap failures\n", membad, fails);
  out ("workers: %u areas, %u pages touched, %u wrong, %u threads started, %u mmap failures\n", wareas, wpages, wbad, wthreads, wfail);
  int fail = bad || membad || wbad || !pages || (nw && !wareas);
  out (fail ? "FAIL\n" : "PASS: registers, flags and stored data kept through first-touch aborts on core 0\n");
  if (res) fclose (res);
  _kernel_setenv ("MWC$Test39Res", fail ? "FAIL" : "PASS");
  return fail;
}
