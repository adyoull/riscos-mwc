/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
/* MWCTest41: is the ARMx6's core 0 computing wrongly under multi-core
   load, with no OS involvement? Core 0 (single-tasking, no SWIs in the
   loop) calls libgcc's __umodsi3 (the routine where 0 A.D.'s M5b showed
   r2 taking r10's value) on a table of inputs and checks every result,
   while MWC threads burn power: NEON multiply-accumulate and big
   memset/memcpy streams (as Mesa's 40-60 MB vertex uploads do).
   t41 [seconds] [threads] [results] [MB per thread] */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <stdarg.h>
#include <pthread.h>
#include <time.h>
#include <arm_neon.h>
#include <kernel.h>

extern unsigned __umodsi3 (unsigned, unsigned);
extern unsigned __udivsi3 (unsigned, unsigned);
static FILE *res;
static void out (const char *fmt, ...)
{
  va_list a; va_start (a, fmt); vprintf (fmt, a); va_end (a);
  if (res) { va_start (a, fmt); vfprintf (res, fmt, a); va_end (a); fflush (res); }
}
static volatile int stop;
static int mb = 8;
static volatile unsigned long long wloops[8];
static volatile float wsink[8];
static void *burn (void *p)
{
  int k = (int) (intptr_t) p;
  size_t n = (size_t) mb << 20;
  uint8_t *a = malloc (n), *b = malloc (n);
  if (!a || !b) return 0;
  float32x4_t q0 = vdupq_n_f32 (1.0f), q1 = vdupq_n_f32 (1.0000001f), q2 = vdupq_n_f32 (0.5f), q3 = vdupq_n_f32 (0.25f);
  unsigned long long l = 0;
  while (!stop)
    {
      for (int i = 0; i < 200000; i++)
        {
          q0 = vmlaq_f32 (q0, q1, q2); q3 = vmlaq_f32 (q3, q2, q1);
          q2 = vmlaq_f32 (q2, q3, q0); q1 = vmlaq_f32 (q1, q0, q3);
        }
      memset (a, (int) l, n);
      memcpy (b, a, n);
      l++;
    }
  wloops[k] = l;
  wsink[k] = vgetq_lane_f32 (q0, 0) + vgetq_lane_f32 (q1, 1) + vgetq_lane_f32 (q2, 2) + vgetq_lane_f32 (q3, 3);
  free (a); free (b);
  return 0;
}
#define NP 4096
static unsigned A[NP], B[NP], R[NP], Q[NP];
int main (int argc, char **argv)
{
  int secs = argc > 1 ? atoi (argv[1]) : 60;
  int nw = argc > 2 ? atoi (argv[2]) : 3;
  res = argc > 3 && argv[3][0] != '-' ? fopen (argv[3], "w") : 0;
  mb = argc > 4 ? atoi (argv[4]) : 8;
  if (nw < 0) nw = 0;
  if (nw > 8) nw = 8;
  out ("MWCTest41: core 0 checks __umodsi3/__udivsi3 on %d inputs again and again, no SWIs; %d MWC threads burn (NEON + %d MB memset/memcpy); %d s\n", NP, nw, mb, secs);
  uint32_t x = 12345;
  for (int i = 0; i < NP; i++)
    {
      x = x * 1103515245u + 12345u; A[i] = x >> (x & 15);
      x = x * 1103515245u + 12345u; B[i] = (x >> (8 + (x & 15))) | 1;
      R[i] = A[i] - (A[i] / B[i]) * B[i];
      Q[i] = A[i] / B[i];
    }
  pthread_t h[8]; pthread_attr_t aw;
  pthread_attr_init (&aw); pthread_attr_setmwc_np (&aw, 1);
  for (int i = 0; i < nw; i++) pthread_create (&h[i], &aw, burn, (void *) (intptr_t) i);
  unsigned long long calls = 0, bad = 0; unsigned la = 0, lb = 0, lr = 0, le = 0;
  time_t t0 = time (0);
  while (time (0) - t0 < secs)
    for (int rep = 0; rep < 50; rep++)
      for (int i = 0; i < NP; i++)
        {
          unsigned r = __umodsi3 (A[i], B[i]);
          unsigned q = __udivsi3 (A[i], B[i]);
          calls += 2;
          if (r != R[i] || q != Q[i]) { bad++; la = A[i]; lb = B[i]; lr = r != R[i] ? r : q; le = r != R[i] ? R[i] : Q[i]; }
        }
  stop = 1;
  unsigned long long wl = 0;
  for (int i = 0; i < nw; i++) { pthread_join (h[i], 0); wl += wloops[i]; }
  out ("core 0: %llu calls, %llu wrong", calls, bad);
  if (bad) out (" (last: %u op %u gave %u, should be %u)", la, lb, lr, le);
  out ("; threads: %llu burn rounds\n", wl);
  int fail = bad || !calls;
  out (fail ? "FAIL\n" : "PASS: core 0's divisions right under multi-core load\n");
  if (res) fclose (res);
  _kernel_setenv ("MWC$Test41Res", fail ? "FAIL" : "PASS");
  return fail;
}
