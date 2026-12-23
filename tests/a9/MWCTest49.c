/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
/* MWCTest49: thread control under stress, for MWC 1.18's fixes. Raw MWC
   threads (no UnixLib), so any may be killed.
   1 suspend / resume / suspend at once, 1000 times: each suspension comes,
     and the thread stands still until it's resumed.
   2 priority: lowered, then put back: what MWC then reports.
   3 killed while it makes forwarded SWIs, 200 times: it stays ended.
   4 finished, its stack filled at once, 1000 times: nothing written to it
     after it said it had finished.
   5 (RISC OS on Linux) OS_Exit on a worker gives an error.
   t49 [results [suspensions]] */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <stdarg.h>
#include <kernel.h>
#define B 0x7B140
static FILE *res;
static void out (const char *fmt, ...)
{ va_list a; va_start (a, fmt); vprintf (fmt, a); va_end (a);
  if (res) { va_start (a, fmt); vfprintf (res, fmt, a); va_end (a); fflush (res); } }
typedef struct { unsigned r[7]; int v; } R;
#define SVC(num, R_) do { \
  register unsigned r0 __asm__ ("r0") = (R_)->r[0]; register unsigned r1 __asm__ ("r1") = (R_)->r[1]; \
  register unsigned r2 __asm__ ("r2") = (R_)->r[2]; register unsigned r3 __asm__ ("r3") = (R_)->r[3]; \
  register unsigned r4 __asm__ ("r4") = (R_)->r[4]; register unsigned r5 __asm__ ("r5") = (R_)->r[5]; \
  register unsigned r6 __asm__ ("r6") = (R_)->r[6]; register unsigned r7 __asm__ ("r7") = 0; \
  register unsigned r8 __asm__ ("r8") = 0; register unsigned r9 __asm__ ("r9") = 0; unsigned f_; \
  __asm__ volatile ("svc %11\n\tmov %10, #0\n\torrvs %10, %10, #0x10000000\n\torrcs %10, %10, #0x20000000" : "+r" (r0), "+r" (r1), "+r" (r2), "+r" (r3), "+r" (r4), "+r" (r5), "+r" (r6), "+r" (r7), "+r" (r8), "+r" (r9), "=&r" (f_) \
                    : "i" (num) : "lr", "cc", "memory"); \
  (R_)->r[0] = r0; (R_)->r[1] = r1; (R_)->r[2] = r2; (R_)->v = (f_ >> 28) & 1; } while (0)
static unsigned rate;
static uint64_t now (void) { R r = { { 0 } }; SVC (B + 14, &r); rate = r.r[2]; return r.r[0] | (uint64_t) r.r[1] << 32; }
static void waitus (int us) { uint64_t t = now () + (uint64_t) rate * us / 1000000; while (now () < t) ; }
static unsigned create (void *fn, void *arg, char *stk, int size)
{ R r = { { (unsigned) fn, (unsigned) arg, ((unsigned) stk + size) & ~7, 0, 0 } }; SVC (B + 1, &r); return r.v ? 0 : r.r[0]; }
static int state (unsigned h) { R r = { { h } }; SVC (B + 6, &r); return r.v ? -1 : (int) r.r[0]; }
static int ended (unsigned h, int ms) { uint64_t t = now () + (uint64_t) rate * ms / 1000; int s; while ((s = state (h)) < 3 || s > 5) if (now () > t) return -1; return s; }
static void tfree (unsigned h) { R r = { { h } }; SVC (B + 7, &r); }
static void tkill_ (unsigned h) { R r = { { h } }; SVC (B + 8, &r); }

static volatile unsigned count, go, served, xerr;
static int spin (void *p) { (void) p; for (;;) count++; }
static int swis (void *p) { (void) p; for (;;) { R r = { { 0, 0, 0 } }; SVC (0x2006D /* OS_PlatformFeatures 0 */, &r); served++; } }
static int quick (void *p) { return (int) p + 1; }
static int xit (void *p) { (void) p; R r = { { 0, 0x58454241, 0 } }; SVC (0x20011, &r); xerr = r.v ? *(unsigned *) r.r[0] : 1; return 0; }

int main (int argc, char **argv)
{
  if (argc > 1) res = fopen (argv[1], "w");
  R r = { { 0 } }; SVC (B, &r); if (r.v) { out ("MWCTest49: MWC isn't loaded\nFAIL\n"); return 1; }
  int ver = r.r[0], fail = 0; now ();
  R m = { { 18, (unsigned) "IXSupport" } }; SVC (0x2001E, &m); int lin = !m.v;
  out ("MWCTest49: MWC %d.%02d%s\n", ver / 100, ver % 100, lin ? " (RISC OS on Linux)" : "");
  enum { SS = 16384 }; char *stk = malloc (SS); memset (stk, 0, SS);
  /* 1 */
  unsigned h = create (spin, 0, stk, SS); if (!h) { out ("no thread\nFAIL\n"); return 1; }
  waitus (20000); int late = 0, moved = 0; uint64_t worst = 0; int i;
  int ns = argc > 2 ? atoi (argv[2]) : 1000;
  for (i = 0; i < ns; i++)
    { uint64_t t0 = now (); r = (R) { { h, 0 } }; SVC (B + 22, &r);
      while (!r.v && !r.r[0] && now () - t0 < 2ull * rate) { r = (R) { { h, 1 } }; SVC (B + 22, &r); }
      if (r.v || !r.r[0])
	{ late++; out ("  1: suspension %d: %s &%X after %.1f ms; thread state %d\n", i, r.v ? "error" : "answer", r.v ? *(unsigned *) r.r[0] : r.r[0], (now () - t0) * 1e3 / rate, state (h)); break; }
      uint64_t d = now () - t0; if (d > worst) worst = d;
      unsigned c = count; if (!(i & 7)) waitus (300); if (count != c) moved++;
      r = (R) { { h } }; SVC (B + 23, &r); if (i & 1) waitus (i % 50 * 10); }
  out ("  1 suspended %d times: %d never came, moved while suspended %d; longest %.0f us\n", i, late, moved, worst * 1e6 / rate);
  if (late || moved) fail = 1;
  /* 2 */
  if (late) { r = (R) { { h } }; SVC (B + 23, &r); }
  int p[4]; int set[3] = { -3, 0, 2 };
  for (i = 0; i < 3; i++) { r = (R) { { h, (unsigned) set[i] } }; SVC (B + 28, &r); r = (R) { { h, 0x80000000u } }; SVC (B + 28, &r); p[i] = r.r[0]; }
  out ("  2 priority set to -3, 0, 2: reported %d, %d, %d\n", p[0], p[1], p[2]);
  if (ver >= 118 && !lin && (p[0] != -3 || p[1] != 0 || p[2] != 2)) fail = 1;
  tkill_ (h); if (ended (h, 2000) != 4) { out ("  not killed\n"); fail = 1; } tfree (h);
  /* 3 */
  int bad = 0, stuck = 0; unsigned tot = 0;
  for (i = 0; i < 200; i++)
    { served = 0; h = create (swis, 0, stk, SS); if (!h) { bad++; break; }
      waitus (500 + i % 40 * 50); tkill_ (h); if (ended (h, 2000) != 4) { stuck++; break; }
      waitus (500); if (state (h) != 4) bad++; tot += served; tfree (h); }
  out ("  3 killed during forwarded SWIs %d times (%u SWIs): %d stuck, %d didn't stay ended\n", i, tot, stuck, bad); if (bad || stuck) fail = 1;
  /* 4 */
  bad = stuck = 0;
  for (i = 0; i < 1000; i++)
    { h = create (quick, (void *) i, stk, SS); if (!h) { stuck++; break; }
      if (ended (h, 2000) != 3) { stuck++; break; }
      memset (stk, 0xA5, SS); r = (R) { { h } }; SVC (B + 6, &r); if (r.r[1] != (unsigned) i + 1) bad++;
      waitus (100); for (int k = 0; k < SS; k++) if (stk[k] != (char) 0xA5) { bad++; break; } tfree (h); }
  out ("  4 finished %d times: %d stuck, %d wrong result or stack written after\n", i, stuck, bad); if (bad || stuck) fail = 1;
  /* 5 */
  if (lin && ver >= 118)
    { h = create (xit, 0, stk, SS); int e = ended (h, 2000); out ("  5 OS_Exit on a worker: error &%X, state %d\n", xerr, e); if (xerr != 0x824411 || e != 3) fail = 1; }
  out ("%s\n", fail ? "FAIL" : "PASS"); if (res) fclose (res); return fail;
}
