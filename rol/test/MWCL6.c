/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
/* MWCL6: MWC for RISC OS on Linux 1.24's fixes. Raw MWC threads.
   1 two threads touch a new dynamic area at the same time: neither faults.
   2 the same with MWC_FutexWait: 1 (the value differs), never 3.
   3 a code sync on a worker of an area not touched there yet, and of
     everything (that one on core 0). QEMU's cache operations never fault, so
     only real hardware can leave a range part done.
   4 code written on core 0 and synced on a worker runs right.
   5 MWC_Kill of one thread while another is busy.
   mwcl6 [results [rounds]] */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <stdarg.h>
#include <kernel.h>
#define B 0x7B140
#ifndef DEBUG
#define DEBUG 0
#endif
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
enum { SS = 32768 };
static unsigned da_make (unsigned size, unsigned *base)
{ R r = { { 0, -1u, size, -1u, 0x80, 0x100000, 0 } };
  register unsigned r0 __asm__ ("r0") = 0, r1 __asm__ ("r1") = -1u, r2 __asm__ ("r2") = size, r3 __asm__ ("r3") = -1u,
    r4 __asm__ ("r4") = 0x80, r5 __asm__ ("r5") = 0x100000, r6 __asm__ ("r6") = 0, r7 __asm__ ("r7") = 0,
    r8 __asm__ ("r8") = (unsigned) "MWCL6"; unsigned f; (void) r;
  __asm__ volatile ("svc 0x20066\n\tmov %0, #0\n\tmovvs %0, #1" : "=&r" (f), "+r" (r0), "+r" (r1), "+r" (r2), "+r" (r3), "+r" (r4), "+r" (r5), "+r" (r6), "+r" (r7), "+r" (r8) : : "lr", "cc", "memory");
  *base = r3; return f ? 0 : r1; }
static void da_gone (unsigned n) { R r = { { 1, n } }; SVC (0x20066, &r); }
static unsigned lxflush (unsigned a, unsigned b)
{ register unsigned r0 __asm__ ("r0") = a, r1 __asm__ ("r1") = b, r2 __asm__ ("r2") = 0, r7 __asm__ ("r7") = 0xF0002;
  __asm__ volatile ("svc 0x79EC0" : "+r" (r0) , "+r" (r1), "+r" (r2), "+r" (r7) : : "r3", "lr", "cc", "memory"); return r0; }
static unsigned fwds (void) { unsigned b[128]; R r = { { (unsigned) b, sizeof b } }; SVC (B + 15, &r); return b[13]; }

static volatile unsigned at, here, wret[2], wx[2], sy[8], count;
static int touch (void *p) { unsigned k = (unsigned) p, a; __atomic_add_fetch (&here, 1, 5); while (!(a = at)) ; *(volatile unsigned *) (a + 64 * k) = k + 1; return 0; }
static int fwait (void *p) { unsigned k = (unsigned) p, a; __atomic_add_fetch (&here, 1, 5); while (!(a = at)) ; R r = { { a, 1, 0, 0 } }; SVC (B + 3, &r); wret[k] = r.r[0]; wx[k] = r.r[1]; return 0; }
static int spin (void *p) { (void) p; for (;;) count++; }
static int syncs (void *p) { (void) p;
  sy[0] = lxflush (at, at + 4096);
  R r = { { 1, at, at + 4092 } }; SVC (0x2006E, &r); sy[1] = r.v;
  return 0; }
static int whole (void *p) { (void) p; R r = { { 0, 5, 6 } }; SVC (0x2006E, &r); sy[2] = r.v || r.r[0] || r.r[1] != 5 || r.r[2] != 6; return 0; }
static int range (void *p) { (void) p; R r = { { 1, at, at + 4092 } }; SVC (0x2006E, &r); sy[3] = r.v; return 0; }
static int lxall (void *p) { (void) p; sy[4] = lxflush (0x8000, 0x20000000); return 0; }
static volatile int which;
static int jit (void *p) { unsigned a = (unsigned) p; R r = { { which, a, a + 4 } }; SVC (0x2006E, &r); return ((int (*) (void)) a) (); }
static int resultof (unsigned h) { R r = { { h } }; SVC (B + 6, &r); return r.r[1]; }

int main (int argc, char **argv)
{
  if (argc > 1) res = fopen (argv[1], "w");
  int rounds = argc > 2 ? atoi (argv[2]) : 300, fail = 0, i, m;
  R r = { { 0 } }; SVC (B, &r); if (r.v) { out ("MWCL6: MWC isn't loaded\nFAIL\n"); return 1; }
  out ("MWCL6: MWC %d.%02d, %d worker cores\n", r.r[0] / 100, r.r[0] % 100, r.r[1]); now ();
  char *s1 = malloc (SS), *s2 = malloc (SS); memset (s1, 0, SS); memset (s2, 0, SS);
  unsigned h1 = create (spin, 0, s1, SS), n, base; waitus (5000); tkill_ (h1); tfree (h1);	/* the helper is made */
  for (m = 0; m < 2; m++)
    {
      int bad = 0, three = 0, stuck = 0, noda = 0;
      for (i = 0; i < rounds; i++)
	{
	  at = 0; here = 0; wret[0] = wret[1] = 99;
	  unsigned a = create (m ? fwait : touch, (void *) 0, s1, SS), b = create (m ? fwait : touch, (void *) 1, s2, SS);
	  if (!a || !b) { out ("  no thread\nFAIL\n"); return 1; }
	  uint64_t t = now () + rate; while (here < 2 && now () < t) ;
	  n = da_make (65536, &base); if (!n) { noda++; at = (unsigned) &sy; }
	  else at = base;
	  int x = ended (a, 3000), y = ended (b, 3000);
	  if (x < 0 || y < 0) stuck++; else bad += (x == 5) + (y == 5);
	  if (x < 0) tkill_ (a); if (y < 0) tkill_ (b);
	  tfree (a); tfree (b);
	  if (m) { three += (wret[0] == 3) + (wret[1] == 3); if (DEBUG && (wret[0] == 3 || wret[1] == 3)) out ("    round %d: %u %x, %u %x at %x\n", i, wret[0], wx[0], wret[1], wx[1], base); }
	  if (n) { if (!m && !bad && (((unsigned *) base)[0] != 1 || ((unsigned *) base)[16] != 2)) bad++; da_gone (n); }
	}
      if (!m) out ("  1 two threads touch a new area, %d times: %d threads faulted, %d stuck (no area %d)\n", rounds, bad, stuck, noda);
      else out ("  2 MWC_FutexWait there, %d times: %d said the address isn't readable, %d faulted, %d stuck\n", rounds, three, bad, stuck);
      fail |= bad || three || stuck || noda;
    }
  n = da_make (65536, &base); at = base; ((unsigned *) base)[0] = 1;
  unsigned f0 = fwds (), h = create (range, 0, s1, SS); i = ended (h, 3000); tfree (h); unsigned f1 = fwds ();
  h = create (syncs, 0, s1, SS); ended (h, 3000); tfree (h); 
  h = create (lxall, 0, s1, SS); ended (h, 3000); tfree (h); unsigned f2 = fwds ();
  h = create (whole, 0, s1, SS); m = ended (h, 3000); tfree (h); unsigned f3 = fwds ();
  out ("  3 sync of an area not touched on the worker: state %d, sent to core 0 %d; Linux's own answer there %d (right: 0)\n", i, f1 - f0, (int) sy[0]);
  out ("    whole: state %d, registers %s, sent to core 0 %d (right: 1); Linux's cacheflush of &8000 to &20000000 gives %d\n", m, sy[2] ? "WRONG" : "kept", f3 - f2, (int) sy[4]);
  fail |= sy[0] || sy[1] || sy[2] || sy[3] || f3 - f2 != 1 || i != 3 || m != 3;
  int wrong = 0;
  for (i = 0; i < 400; i++)
    { unsigned *c = i & 1 ? (unsigned *) base + 1024 : (unsigned *) ((char *) s2 + 64); which = (i >> 1) & 1;
      c[0] = 0xE3A00000u | (i & 255); c[1] = 0xE12FFF1Eu; h = create (jit, c, s1, SS);
      int st = ended (h, 3000); if (st != 3 || resultof (h) != (i & 255)) wrong++; tfree (h); }
  out ("  4 code written on core 0, synced and run on a worker, 400 times: %d wrong\n", wrong); fail |= wrong;
  da_gone (n);
  int late = 0; uint64_t worst = 0, sum = 0; unsigned bz = create (spin, 0, s2, SS); waitus (20000);
  for (i = 0; i < 200; i++)
    { h = create (spin, 0, s1, SS); waitus (2000); uint64_t t = now (); tkill_ (h); t = now () - t; if (state (h) != 4) late++; sum += t; if (t > worst) worst = t; tfree (h); }
  i = state (bz); tkill_ (bz); tfree (bz);
  out ("  5 one thread killed beside a busy one, 200 times: %d not ended; %u us average, longest %u; the busy one: state %d (right: 1)\n", late, (unsigned) (sum * 1000000 / rate / 200), (unsigned) (worst * 1000000 / rate), i);
  fail |= late || i != 1;
  r.r[0] = 0; SVC (B + 11, &r);
  out (fail ? "FAIL\n" : "PASS\n"); return fail;
}
