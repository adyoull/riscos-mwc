/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
/* MWCL7: futex wakes with two copies of one program running, as two Wimp
   tasks with their words at the same addresses. Copy A and copy B each hand
   turns to their own thread for some seconds; a second thread of B sleeps on
   a word that A keeps waking.
   mwcl7 A|B results [seconds] */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <kernel.h>
#define B 0x7B140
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
enum { SS = 32768 };
static volatile unsigned w, ack, z, stop, odd, zodd, cross, wakes;
static char s1[SS] __attribute__ ((aligned (8))), s2[SS] __attribute__ ((aligned (8)));
static unsigned wake (volatile unsigned *a, unsigned n) { R r = { { (unsigned) a, n } }; SVC (B + 4, &r); return r.r[0]; }
static int turns (void *p)
{ unsigned seen = 0;
  for (;;)
    { while (w == seen) { R r = { { (unsigned) &w, seen, 0, 0 } }; SVC (B + 3, &r); if (r.r[0] == 0 && w == seen) odd++; }
      seen = w; if (stop) return 7;
      if (p) cross += wake (&z, 0x7FFFFFFF);		/* A's thread: B's sleeper isn't its own */
      ack = seen; wake (&ack, 1); } }
static int sleeper (void *p) { (void) p; while (!z) { R r = { { (unsigned) &z, 0, 0, 0 } }; SVC (B + 3, &r); if (r.r[0] == 0 && !z) zodd++; } return 8; }
int main (int argc, char **argv)
{
  int a = argc > 1 && argv[1][0] == 'A', secs = argc > 3 ? atoi (argv[3]) : 30; static unsigned blk[64]; static unsigned msgs[1];
  FILE *f = fopen (argc > 2 ? argv[2] : "MWCL7", "w"); if (!f) return 1;
  R r = { { 310, 0x4B534154, (unsigned) (a ? "MWCL7 A" : "MWCL7 B"), (unsigned) msgs } }; SVC (0x600C0, &r); if (r.v) { fprintf (f, "no Wimp\nFAIL\n"); return 1; }
  r.r[0] = 0; SVC (B, &r); fprintf (f, "MWCL7 %s: MWC %d.%02d, words at %p\n", argv[1], r.r[0] / 100, r.r[0] % 100, (void *) &w);
  for (int i = 0; i < 20; i++) { R p = { { 0, (unsigned) blk } }; SVC (0x600C7, &p); }	/* the desktop runs, and both copies */
  R m = { { 0 } }; SVC (0x20042, &m); unsigned t0 = m.r[0]; uint64_t end = now () + (uint64_t) rate * secs, tm;
  unsigned h = create (turns, (void *) a, s1, SS), g = a ? 1 : create (sleeper, 0, s2, SS);
  if (!h || !g) { fprintf (f, "no thread\nFAIL\n"); return 1; }
  unsigned n = 0, lost = 0, none = 0, more = 0, polls = 0;
  while (now () < end)
    { uint64_t q = now () + rate / 50; while (state (h) != 2 && now () < q) ; waitus (100);
      n++; w++; unsigned k = wake (&w, 1); if (k == 0) none++; if (k > 1) more++;
      if (a) cross += wake (&z, 0x7FFFFFFF);
      tm = now () + rate * 2; while (ack != w && now () < tm) { R c = { { (unsigned) &ack, w - 1, 0, 0 } }; SVC (B + 21, &c); }
      if (ack != w) { lost++; wake (&w, 0x7FFFFFFF); }
      if ((n & 3) == 0) { R p = { { 0, (unsigned) blk } }; SVC (0x600C7, &p); polls++; } }
  SVC (0x20042, &m);
  stop = 1; w++; wake (&w, 1); int e = ended (h, 3000), e2 = 3; if (!a) { z = 1; wake (&z, 1); e2 = ended (g, 3000); }
  int bad = lost || more || cross || zodd || e != 3 || e2 != 3;
  fprintf (f, "  %u turns, %u polls, from %u to %u cs: %u lost; %u found nobody asleep yet, %u woke more than one\n", n, polls, t0, m.r[0], lost, none, more);
  fprintf (f, "  A's wakes that found B's sleeper %u; woken with no wake of its own: thread %u, B's sleeper %u; ended %d %d\n%s\n", cross, odd, zodd, e, e2, bad ? "FAIL" : "PASS");
  fclose (f); r.r[0] = 0; SVC (B + 11, &r); return bad;
}
