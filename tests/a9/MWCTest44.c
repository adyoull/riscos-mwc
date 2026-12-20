/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
/* MWCTest44: 0 A.D.'s M5b keeps coming back as one instruction in libgcc's
   __umodsi3 (rsbs r2, r2, #31) executing with Rn = r10, from intact
   memory, with no interrupt at that point (timer, doorbell, GPU all
   cleared). What 0 A.D. has and MWCTest41 hadn't: JIT threads on the
   worker cores (SpiderMonkey's helpers and Ion) writing code and calling
   OS_SynchroniseCodeAreas, which MWC does on the worker with broadcast
   maintenance (ICIMVAU/BPIMVA by address, or ICIALLUIS/BPIALLIS for the
   whole form). Core 0 checks __umodsi3/__udivsi3 results nonstop while
   MWC threads JIT like that (and one streams memory).
   With evict set, core 0 runs 64 KB of generated code (twice the L1
   instruction cache) after every 64 checks, so __umodsi3's lines are
   fetched again from L2 or memory each time, as in a big program.
   t44 [seconds] [jit threads] [results] [whole-sync every n blocks, 0 never] [evict 0/1] */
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

extern unsigned __umodsi3 (unsigned, unsigned);
extern unsigned __udivsi3 (unsigned, unsigned);
static FILE *res;
static void out (const char *fmt, ...)
{
  va_list a; va_start (a, fmt); vprintf (fmt, a); va_end (a);
  if (res) { va_start (a, fmt); vfprintf (res, fmt, a); va_end (a); fflush (res); }
}
static volatile int stop;
static int wholeevery = 64;
extern uint32_t runcode (void *);
__asm__ (".global runcode\n"
         "runcode: push {r4-r11, lr}\n mov r12, r0\n mov r0, #0\n"
         " mov r8, #0x40000000\n mov r10, #0x10000000\n blx r12\n pop {r4-r11, pc}\n");
#define NJ 2048
#define NT 8
static uint32_t jbuf[NT][4][NJ + 8] __attribute__ ((aligned (4096)));
static volatile unsigned long long tblocks[NT], tbad[NT], twhole[NT];
static void *jitter (void *p)
{
  int t = (int) (intptr_t) p;
  unsigned k = 7 + t * 31, n = 0;
  while (!stop)
    {
      uint32_t *jc = jbuf[t][n & 3];
      int len = 256 + (int) ((k * 97) % (NJ - 256));
      for (int i = 0; i < len; i++) jc[i] = 0xE2800000u | (k & 0xFF);
      jc[len] = 0xE12FFF1Eu;
      _kernel_swi_regs r;
      if (wholeevery && (n % wholeevery) == wholeevery - 1)
        { r.r[0] = 0; twhole[t]++; }
      else
        { r.r[0] = 1; r.r[1] = (int) jc; r.r[2] = (int) (jc + len); }
      _kernel_swi (OS_SynchroniseCodeAreas, &r, &r);
      uint32_t v = runcode (jc);
      if (v != (uint32_t) len * (k & 0xFF)) tbad[t]++;
      tblocks[t]++;
      k++; n++;
    }
  return 0;
}
static volatile unsigned long long sloops;
static void *streamer (void *p)
{
  (void) p;
  size_t n = 8 << 20;
  uint8_t *a = malloc (n), *b = malloc (n);
  if (!a || !b) return 0;
  while (!stop) { memset (a, (int) sloops, n); memcpy (b, a, n); sloops++; }
  free (a); free (b);
  return 0;
}
#define NE (16384)
static uint32_t ecode[NE + 4] __attribute__ ((aligned (4096)));
#define NP 4096
static unsigned A[NP], B[NP], R[NP], Q[NP];
static unsigned __attribute__ ((noinline)) viacall (unsigned a, unsigned b) { return __umodsi3 (a, b) + 1; }
int main (int argc, char **argv)
{
  int secs = argc > 1 ? atoi (argv[1]) : 60;
  int nj = argc > 2 ? atoi (argv[2]) : 3;
  res = argc > 3 && argv[3][0] != '-' ? fopen (argv[3], "w") : 0;
  wholeevery = argc > 4 ? atoi (argv[4]) : 64;
  int evict = argc > 5 ? atoi (argv[5]) : 0;
  if (nj < 0) nj = 0;
  if (nj > NT) nj = NT;
  out ("MWCTest44: core 0 checks __umodsi3/__udivsi3 nonstop%s; %d MWC threads JIT (write, OS_SynchroniseCodeAreas, run, check; the whole form every %d blocks) and one streams 8 MB memset/memcpy; %d s\n", evict ? " (64 KB of other code run after every 64 checks, so it's fetched again)" : "", nj, wholeevery, secs);
  for (int i = 0; i < NE; i++) ecode[i] = 0xE2800001u;
  ecode[NE] = 0xE12FFF1Eu;
  { _kernel_swi_regs r; r.r[0] = 1; r.r[1] = (int) ecode; r.r[2] = (int) (ecode + NE + 1); _kernel_swi (OS_SynchroniseCodeAreas, &r, &r); }
  unsigned long long evruns = 0, evbad = 0;
  uint32_t x = 12345;
  for (int i = 0; i < NP; i++)
    {
      x = x * 1103515245u + 12345u; A[i] = x >> (x & 15);
      x = x * 1103515245u + 12345u; B[i] = (x >> (8 + (x & 15))) | 1;
      R[i] = A[i] - (A[i] / B[i]) * B[i];
      Q[i] = A[i] / B[i];
    }
  pthread_t h[NT], hs; pthread_attr_t aw;
  pthread_attr_init (&aw); pthread_attr_setmwc_np (&aw, 1);
  for (int i = 0; i < nj; i++) pthread_create (&h[i], &aw, jitter, (void *) (intptr_t) i);
  pthread_create (&hs, &aw, streamer, 0);
  unsigned long long calls = 0, bad = 0; unsigned la = 0, lb = 0, lr = 0, le = 0;
  time_t t0 = time (0);
  while (time (0) - t0 < secs)
    for (int rep = 0; rep < 20; rep++)
      for (int i = 0; i < NP; i++)
        {
          unsigned r = __umodsi3 (A[i], B[i]);
          unsigned q = __udivsi3 (A[i], B[i]);
          unsigned c = viacall (A[i], B[i]);
          calls += 3;
          if (evict && (i & 63) == 63)
            { if (runcode (ecode) != NE) evbad++; evruns++; }
          if (r != R[i] || q != Q[i] || c != R[i] + 1)
            { bad++; la = A[i]; lb = B[i]; lr = r != R[i] ? r : q != Q[i] ? q : c; le = r != R[i] ? R[i] : q != Q[i] ? Q[i] : R[i] + 1; }
        }
  stop = 1;
  unsigned long long tb = 0, tw = 0, tx = 0;
  for (int i = 0; i < nj; i++) { pthread_join (h[i], 0); tb += tblocks[i]; tw += twhole[i]; tx += tbad[i]; }
  pthread_join (hs, 0);
  out ("core 0: %llu calls, %llu wrong", calls, bad);
  if (bad) out (" (last: %u op %u gave %u (&%08X), should be %u)", la, lb, lr, lr, le);
  if (evict) out ("; evicting code runs %llu, %llu wrong", evruns, evbad);
  out ("\njit threads: %llu blocks written, synced and run (%llu whole-form syncs), %llu wrong; stream rounds %llu\n", tb, tw, tx, sloops);
  int fail = bad || tx || evbad || !calls;
  out (fail ? "FAIL\n" : "PASS: core 0's divisions right while the workers JIT\n");
  if (res) fclose (res);
  _kernel_setenv ("MWC$Test44Res", fail ? "FAIL" : "PASS");
  return fail;
}
