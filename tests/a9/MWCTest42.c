/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
/* MWCTest42: 0 A.D.'s ARMx6 crashes are all one instruction behaving as if
   bit 19 were set (Rn read as Rn+8: rsbs r2->r10, cmp r3->r11,
   ldr [r3]->[r11]) while the code in memory is intact (*MWCWatch). Does
   core 0 ever fetch an instruction (or load a word) with a bit wrong,
   when MWC threads stream memory? Core 0 runs 4 MB of generated code
   (add r0, r0, #1 x 1M; a bit-19 fetch makes it add r0, r8, #1, with
   r8 = &40000000) and checks a 16 MB data pattern, over and over.
   t42 [seconds] [threads] [results] [MB per thread] */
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
#include <swis.h>

#define NI (1 << 20)
static uint32_t code[NI + 64] __attribute__ ((aligned (4096)));
#define ND (4 << 20)
static uint32_t data[ND];
extern uint32_t runcode (void *);
__asm__ (".global runcode\n"
         "runcode: push {r4-r11, lr}\n"
         " mov r12, r0\n mov r0, #0\n mov r8, #0x40000000\n mov r9, #0x20000000\n"
         " mov r10, #0x10000000\n mov r11, #0x08000000\n"
         " blx r12\n pop {r4-r11, pc}\n");
static FILE *res;
static void out (const char *fmt, ...)
{
  va_list a; va_start (a, fmt); vprintf (fmt, a); va_end (a);
  if (res) { va_start (a, fmt); vfprintf (res, fmt, a); va_end (a); fflush (res); }
}
static volatile int stop;
static int mb = 8;
static volatile unsigned long long wloops[8];
static void *burn (void *p)
{
  int k = (int) (intptr_t) p;
  size_t n = (size_t) mb << 20;
  uint8_t *a = malloc (n), *b = malloc (n);
  if (!a || !b) return 0;
  unsigned long long l = 0;
  while (!stop)
    {
      memset (a, (int) l, n);
      memcpy (b, a, n);
      l++;
    }
  wloops[k] = l;
  free (a); free (b);
  return 0;
}
static inline uint32_t pat (uint32_t i, uint32_t s) { return (i * 2654435761u) ^ s; }
int main (int argc, char **argv)
{
  int secs = argc > 1 ? atoi (argv[1]) : 60;
  int nw = argc > 2 ? atoi (argv[2]) : 3;
  res = argc > 3 && argv[3][0] != '-' ? fopen (argv[3], "w") : 0;
  mb = argc > 4 ? atoi (argv[4]) : 8;
  if (nw < 0) nw = 0;
  if (nw > 8) nw = 8;
  out ("MWCTest42: core 0 runs 4 MB of code (1M x add r0, r0, #1) and checks a 16 MB pattern; %d MWC threads stream %d MB memset/memcpy; %d s\n", nw, mb, secs);
  for (int i = 0; i < NI; i++) code[i] = 0xE2800001u;   /* add r0, r0, #1 */
  code[NI] = 0xE12FFF1Eu;                               /* bx lr */
  _kernel_swi_regs r;
  r.r[0] = 1; r.r[1] = (int) code; r.r[2] = (int) (code + NI + 1);
  _kernel_swi (OS_SynchroniseCodeAreas, &r, &r);
  uint32_t seed = 0x5A5A1234u;
  for (int i = 0; i < ND; i++) data[i] = pat (i, seed);
  pthread_t h[8]; pthread_attr_t aw;
  pthread_attr_init (&aw); pthread_attr_setmwc_np (&aw, 1);
  for (int i = 0; i < nw; i++) pthread_create (&h[i], &aw, burn, (void *) (intptr_t) i);
  unsigned long long passes = 0, cbad = 0, words = 0, dbad = 0;
  uint32_t lastres = 0, dxor = 0, lastaddr = 0, lastgot = 0, lastexp = 0;
  unsigned bitc[32] = { 0 };
  time_t t0 = time (0);
  while (time (0) - t0 < secs)
    {
      uint32_t v = runcode (code);
      passes++;
      if (v != NI) { cbad++; lastres = v; }
      if ((passes & 3) == 0)
        {
          for (int i = 0; i < ND; i++)
            {
              uint32_t w = data[i], e = pat (i, seed);
              if (w != e)
                {
                  dbad++; dxor |= w ^ e; lastaddr = (uint32_t) &data[i]; lastgot = w; lastexp = e;
                  for (int b = 0; b < 32; b++) if ((w ^ e) >> b & 1) bitc[b]++;
                  data[i] = e;
                }
            }
          words += ND;
        }
    }
  stop = 1;
  unsigned long long wl = 0;
  for (int i = 0; i < nw; i++) { pthread_join (h[i], 0); wl += wloops[i]; }
  out ("code: %llu passes of 1M instructions, %llu wrong", passes, cbad);
  if (cbad)
    {
      uint32_t k = lastres >= 0x08000000u ? lastres : 0;
      out (" (last result &%08X", lastres);
      if (lastres >= 0x40000000u && lastres < 0x40000000u + NI + 1)
        out (": an add read r8 at instruction %u, &%08X", NI - (lastres - 0x40000000u) + 1 - 1, (uint32_t) &code[NI - (lastres - 0x40000000u)]);
      out (")");
      (void) k;
    }
  out ("\ndata: %llu words checked, %llu wrong", words, dbad);
  if (dbad)
    {
      out (" (bits seen wrong &%08X; last at &%08X: &%08X, should be &%08X; by bit:", dxor, lastaddr, lastgot, lastexp);
      for (int b = 0; b < 32; b++) if (bitc[b]) out (" %d:%u", b, bitc[b]);
      out (")");
    }
  out ("\nthreads: %llu stream rounds\n", wl);
  int fail = cbad || dbad || !passes;
  out (fail ? "FAIL\n" : "PASS: no wrong instruction fetch or data word on core 0\n");
  if (res) fclose (res);
  _kernel_setenv ("MWC$Test42Res", fail ? "FAIL" : "PASS");
  return fail;
}
