/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
/* MWCTest45: a RAM test aimed at 0 A.D.'s ARMx6 faults. Every one so far is
   bit 19 of an instruction word read as 1 when memory holds 0, the code
   intact in memory (so the wrong copy came in on a cache fill), and the
   two placed cases sit at page offset &B54: the upper 32 bits of the
   64-bit DDR bus (address bit 2 set), so data line DQ51 (byte lane 6).
   Each MWC thread and core 0 fill their own part of a big buffer (far
   more than the 1 MB L2) with patterns that hold the victim bit at 0
   while its neighbours toggle, or random words, then read it all back
   from RAM and count every wrong bit: by bit number, by lane (address
   bit 2) and by direction.
   t45 [seconds] [threads] [results] [MB in all] */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <stdarg.h>
#include <pthread.h>
#include <time.h>
#include <kernel.h>

static FILE *res;
static void out (const char *fmt, ...)
{
  va_list a; va_start (a, fmt); vprintf (fmt, a); va_end (a);
  if (res) { va_start (a, fmt); vfprintf (res, fmt, a); va_end (a); fflush (res); }
}
static volatile int stop;
#define NPAT 6
static const char *patname[NPAT] = { "bit19 victim, rest 1s", "bit19 victim vs all-0 beats", "bit19 alone 1 (inverse)", "checkerboard", "random", "instruction-like" };
typedef struct
{
  uint64_t *p; size_t n;                    /* 64-bit beats */
  unsigned long long passes, words, bad;
  unsigned long long bit01[64], bit10[64];  /* by bit of the 64-bit beat */
  unsigned long long patbad[NPAT];
  uint32_t firstaddr[4], firstgot[4], firstexp[4]; int nfirst;
  uint32_t seed;
} part;
static inline uint64_t want (int pat, size_t i, uint32_t s)
{
  uint64_t lo, hi;
  switch (pat)
    {
    case 0: lo = 0xFFFFFFFFu; hi = 0xFFF7FFFFu; break;
    case 1: if (i & 1) { lo = 0; hi = 0; } else { lo = 0xFFFFFFFFu; hi = 0xFFF7FFFFu; } break;
    case 2: lo = 0; hi = 0x00080000u; break;
    case 3: lo = (i & 1) ? 0x55555555u : 0xAAAAAAAAu; hi = ~lo & 0xFFFFFFFFu; break;
    case 4: { uint32_t x = (uint32_t) i * 2654435761u ^ s; x ^= x >> 13; x *= 0x5bd1e995u; x ^= x >> 15;
              uint32_t y = x * 1103515245u + 12345u; lo = x; hi = y; } break;
    default: { uint32_t x = (uint32_t) i * 2246822519u ^ s; x ^= x >> 15;
               /* ARM data-processing / load words with bit 19 clear, like E272201F, E1530006, E5933010 */
               static const uint32_t base[8] = { 0xE2722000u, 0xE1530000u, 0xE5933000u, 0xE0422000u, 0xE16F2F10u, 0xE1A00000u, 0xE5912000u, 0xE2833000u };
               lo = (base[x & 7] | (x >> 8 & 0xFFF)) & ~0x00080000u;
               hi = (base[(x >> 3) & 7] | (x >> 20 & 0xFFF)) & ~0x00080000u; } break;
    }
  return lo | hi << 32;
}
static void runpart (part *q)
{
  int pat = 0;
  while (!stop)
    {
      uint32_t s = q->seed + (uint32_t) q->passes * 0x9E3779B9u;
      for (size_t i = 0; i < q->n; i++) q->p[i] = want (pat, i, s);
      __asm__ volatile ("dmb ish" ::: "memory");
      for (size_t i = 0; i < q->n; i++)
        {
          uint64_t g = q->p[i], e = want (pat, i, s);
          if (g != e)
            {
              uint64_t d = g ^ e;
              q->bad++; q->patbad[pat]++;
              for (int b = 0; b < 64; b++)
                if (d >> b & 1) { if (g >> b & 1) q->bit01[b]++; else q->bit10[b]++; }
              if (q->nfirst < 4)
                {
                  int up = (d >> 32) != 0;
                  q->firstaddr[q->nfirst] = (uint32_t) &q->p[i] + (up ? 4 : 0);
                  q->firstgot[q->nfirst] = (uint32_t) (up ? g >> 32 : g);
                  q->firstexp[q->nfirst] = (uint32_t) (up ? e >> 32 : e);
                  q->nfirst++;
                }
            }
        }
      q->words += q->n * 2;
      q->passes++;
      pat = (pat + 1) % NPAT;
    }
}
static void *thr (void *a) { runpart ((part *) a); return 0; }
int main (int argc, char **argv)
{
  int secs = argc > 1 ? atoi (argv[1]) : 60;
  int nw = argc > 2 ? atoi (argv[2]) : 3;
  res = argc > 3 && argv[3][0] != '-' ? fopen (argv[3], "w") : 0;
  int mb = argc > 4 ? atoi (argv[4]) : 48;
  if (nw < 0) nw = 0;
  if (nw > 7) nw = 7;
  int np = nw + 1;
  size_t per = ((size_t) mb << 20) / np / 8;
  part pt[8]; memset (pt, 0, sizeof pt);
  for (int k = 0; k < np; k++)
    {
      pt[k].p = malloc (per * 8 + 64);
      if (!pt[k].p) { out ("MWCTest45: no memory for %d MB\n", mb); return 1; }
      pt[k].p = (uint64_t *) (((uintptr_t) pt[k].p + 63) & ~(uintptr_t) 63);
      pt[k].n = per; pt[k].seed = 0x1234567u * (k + 1);
    }
  out ("MWCTest45: RAM test for bit 19 / data line DQ51: core 0 and %d MWC threads each write and read back %u KB (%d MB in all, L2 is 1 MB) with 6 patterns; %d s\n", nw, (unsigned) (per * 8 >> 10), mb, secs);
  pthread_t h[8]; pthread_attr_t aw;
  pthread_attr_init (&aw); pthread_attr_setmwc_np (&aw, 1);
  for (int k = 1; k < np; k++) pthread_create (&h[k], &aw, thr, &pt[k]);
  time_t t0 = time (0);
  /* core 0: its own part, checking the time between passes */
  {
    part *q = &pt[0];
    int pat = 0;
    while (time (0) - t0 < secs)
      {
        uint32_t s = q->seed + (uint32_t) q->passes * 0x9E3779B9u;
        for (size_t i = 0; i < q->n; i++) q->p[i] = want (pat, i, s);
        __asm__ volatile ("dmb ish" ::: "memory");
        for (size_t i = 0; i < q->n; i++)
          {
            uint64_t g = q->p[i], e = want (pat, i, s);
            if (g != e)
              {
                uint64_t d = g ^ e; q->bad++; q->patbad[pat]++;
                for (int b = 0; b < 64; b++) if (d >> b & 1) { if (g >> b & 1) q->bit01[b]++; else q->bit10[b]++; }
                if (q->nfirst < 4)
                  { int up = (d >> 32) != 0; q->firstaddr[q->nfirst] = (uint32_t) &q->p[i] + (up ? 4 : 0);
                    q->firstgot[q->nfirst] = (uint32_t) (up ? g >> 32 : g); q->firstexp[q->nfirst] = (uint32_t) (up ? e >> 32 : e); q->nfirst++; }
              }
          }
        q->words += q->n * 2; q->passes++; pat = (pat + 1) % NPAT;
      }
  }
  stop = 1;
  for (int k = 1; k < np; k++) pthread_join (h[k], 0);
  unsigned long long words = 0, bad = 0, b01[64] = { 0 }, b10[64] = { 0 }, pb[NPAT] = { 0 };
  for (int k = 0; k < np; k++)
    {
      part *q = &pt[k];
      out ("%s: %llu passes, %llu words, %llu wrong beats\n", k ? "thread" : "core 0", q->passes, q->words, q->bad);
      for (int f = 0; f < q->nfirst; f++)
        out ("  at &%08X (page offset &%03X, %s half): &%08X, should be &%08X\n", q->firstaddr[f], q->firstaddr[f] & 0xFFF,
             (q->firstaddr[f] & 4) ? "upper" : "lower", q->firstgot[f], q->firstexp[f]);
      words += q->words; bad += q->bad;
      for (int b = 0; b < 64; b++) { b01[b] += q->bit01[b]; b10[b] += q->bit10[b]; }
      for (int t = 0; t < NPAT; t++) pb[t] += q->patbad[t];
    }
  out ("all: %llu words checked, %llu wrong beats\n", words, bad);
  if (bad)
    {
      out ("wrong bits (64-bit beat bit: 0->1/1->0; bits 32-63 are the upper word, so 51 is an upper word's bit 19):");
      for (int b = 0; b < 64; b++) if (b01[b] || b10[b]) out (" %d:%llu/%llu", b, b01[b], b10[b]);
      out ("\nby pattern:");
      for (int t = 0; t < NPAT; t++) if (pb[t]) out (" %s %llu;", patname[t], pb[t]);
      out ("\n");
    }
  out (bad ? "FAIL: RAM returned wrong bits\n" : "PASS: no wrong bit read back\n");
  if (res) fclose (res);
  _kernel_setenv ("MWC$Test45Res", bad ? "FAIL" : "PASS");
  return bad != 0;
}
