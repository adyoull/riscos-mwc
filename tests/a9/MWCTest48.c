/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
/* MWCTest48: what MWC 1.18 changed, measured (run it on 1.17 and 1.18).
   1 wake delay: every worker core busy with a low thread (-1); core 0 wakes
     a high one (+4) 400 times: how long until it runs.
   2 ticks: busy threads' speed with no timed wait pending, then with one
     60 s away (it used to make every 1 ms tick the long way).
   3 wake order: four threads asleep on one word, one of them at +2, woken
     one at a time: highest first, then the longest asleep.
   4 a forwarded SWI's C flag: OS_BGet at the end of a file, on a worker.
   5 MWC_CacheOp (clean and invalidate) of 4 MB on a worker: how long.
   t48 [results] */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <stdarg.h>
#include <pthread.h>
#include <kernel.h>

#define B 0x7B140                       /* XMWC_... */
static FILE *res;
static void out (const char *fmt, ...)
{
  va_list a; va_start (a, fmt); vprintf (fmt, a); va_end (a);
  if (res) { va_start (a, fmt); vfprintf (res, fmt, a); va_end (a); fflush (res); }
}
typedef struct { unsigned r[4]; int v, c; } R;
#define SVC(num, R_) do { \
  register unsigned r0 __asm__ ("r0") = (R_)->r[0]; \
  register unsigned r1 __asm__ ("r1") = (R_)->r[1]; \
  register unsigned r2 __asm__ ("r2") = (R_)->r[2]; \
  register unsigned r3 __asm__ ("r3") = (R_)->r[3]; \
  unsigned f_; \
  __asm__ volatile ("svc %5\n\tmov %4, #0\n\torrvs %4, %4, #0x10000000\n\torrcs %4, %4, #0x20000000" : "+r" (r0), "+r" (r1), "+r" (r2), "+r" (r3), "=&r" (f_) \
                    : "i" (num) : "lr", "cc", "memory"); \
  (R_)->r[0] = r0; (R_)->r[1] = r1; (R_)->r[2] = r2; (R_)->r[3] = r3; \
  (R_)->v = (f_ >> 28) & 1; (R_)->c = (f_ >> 29) & 1; } while (0)

static unsigned rate;
static uint64_t now (void) { R r = { { 0 } }; SVC (B + 14, &r); rate = r.r[2]; return r.r[0] | (uint64_t) r.r[1] << 32; }
static int fwait (volatile unsigned *w, unsigned v, uint64_t dl)
{ R r = { { (unsigned) w, v, (unsigned) dl, (unsigned) (dl >> 32) } }; SVC (B + 3, &r); return r.r[0]; }
static void fwake (volatile unsigned *w, int n) { R r = { { (unsigned) w, n } }; SVC (B + 4, &r); }
static void setpri (int p) { R r = { { 0, (unsigned) p } }; SVC (B + 28, &r); }

static volatile int stop, count_on, ready;
static volatile unsigned long long passes[8];
static void *busy (void *p)
{
  int t = (intptr_t) p; volatile unsigned x = t;
  setpri (t >= 4 ? 0 : -1); if (t >= 4) t -= 4;
  __sync_add_and_fetch (&ready, 1);
  while (!stop)
    { for (int i = 0; i < 1000; i++) x = x * 1664525u + 1013904223u; if (count_on) passes[t]++; }
  return NULL;
}
#define NW_ 400
static volatile unsigned word, seen; static volatile uint64_t t_wake; static unsigned lat[NW_];
static void *high (void *p)
{
  setpri (4); __sync_add_and_fetch (&ready, 1);
  for (unsigned i = 0; i < NW_; i++)
    { while (word == i) fwait (&word, i, 0); uint64_t t = now (); lat[i] = (unsigned) (t - t_wake); __sync_synchronize (); seen = i + 1; }
  return NULL;
}
static volatile unsigned never;
static void *timed (void *p) { __sync_add_and_fetch (&ready, 1); fwait (&never, 0, now () + (uint64_t) rate * 60); return NULL; }

static volatile unsigned gate; static volatile int norder; static volatile char order[8]; static volatile int asleep;
static void *waiter (void *p)
{
  int c = (intptr_t) p; if (c == 'H') setpri (2);
  __sync_add_and_fetch (&asleep, 1); fwait (&gate, 0, 0);
  order[__sync_fetch_and_add (&norder, 1)] = c; return NULL;
}
static volatile int bget_c = -1, bget_c2 = -1; static char fname[256];
static void *bget (void *p)
{
  R r = { { 0x4F, (unsigned) fname, 0 } }; SVC (0x2000D, &r); if (r.v || !r.r[0]) return NULL;
  unsigned h = r.r[0];
  r.r[1] = h; SVC (0x2000A, &r); bget_c2 = r.v ? 9 : r.c;
  r.r[1] = h; SVC (0x2000A, &r); bget_c = r.v ? 9 : r.c;
  r.r[0] = 0; r.r[1] = h; SVC (0x2000D, &r); return NULL;
}
static double cache_ms = -1;
static void *cache (void *p)
{ uint64_t t = now (); R r = { { 0, (unsigned) p, (unsigned) p + 0x400000 } }; SVC (B + 20, &r); cache_ms = r.v ? -2 : (now () - t) * 1000.0 / rate; return NULL; }

static void waitms (int ms) { uint64_t t = now () + (uint64_t) rate * ms / 1000; while (now () < t) ; }
static int cmpu (const void *a, const void *b) { unsigned x = *(unsigned *) a, y = *(unsigned *) b; return x < y ? -1 : x > y; }

int main (int argc, char **argv)
{
  if (argc > 1) res = fopen (argv[1], "w");
  R r = { { 0 } }; SVC (B, &r); if (r.v) { out ("MWCTest48: MWC isn't loaded\nFAIL\n"); return 1; }
  int ver = r.r[0], nw = r.r[1]; now ();
  out ("MWCTest48: MWC %d.%02d, %d worker cores, counter %u Hz\n", ver / 100, ver % 100, nw, rate);
  pthread_attr_t aw; pthread_attr_init (&aw); pthread_attr_setmwc_np (&aw, 1);
  pthread_t b[8], h; int fail = 0;
  for (int t = 0; t < nw; t++) pthread_create (&b[t], &aw, busy, (void *) (intptr_t) t);
  pthread_create (&h, &aw, high, 0);
  while (ready < nw + 1) ;
  waitms (50);
  for (unsigned i = 0; i < NW_; i++)
    { waitms (2); for (volatile int k = 0; k < (int) (i * 37 % 97) * 100; k++) ;
      t_wake = now (); __sync_synchronize (); word = i + 1; fwake (&word, 1);
      uint64_t lim = now () + rate; while (seen != i + 1 && now () < lim) ;
      if (seen != i + 1) { out ("  1: wake %u never came\n", i); fail = 1; break; } }
  stop = 1; for (int t = 0; t < nw; t++) pthread_join (b[t], NULL);
  if (!fail) { pthread_join (h, NULL);
    double s = 0; for (int i = 0; i < NW_; i++) s += lat[i]; qsort (lat, NW_, 4, cmpu);
    double u = 1e6 / rate;
    out ("  1 wake delay of a high thread, every core busy: average %.1f us, median %.1f, 95%% under %.1f, longest %.1f\n", s / NW_ * u, lat[NW_ / 2] * u, lat[NW_ * 95 / 100] * u, lat[NW_ - 1] * u); }
  /* 2 */
  unsigned long long sum[4]; pthread_t tw;
  stop = 0; ready = 0; for (int t = 0; t < nw; t++) pthread_create (&b[t], &aw, busy, (void *) (intptr_t) (t + 4));
  while (ready < nw) ;
  for (int ph = 0; ph < 4; ph++)
    { if (ph == 1) { pthread_create (&tw, &aw, timed, 0); while (ready < nw + 1) ; }
      if (ph == 2) { never = 1; fwake (&never, 1); pthread_join (tw, NULL); never = 0; }
      if (ph == 3) { pthread_create (&tw, &aw, timed, 0); while (ready < nw + 2) ; }
      waitms (100); for (int t = 0; t < nw; t++) passes[t] = 0; uint64_t t0 = now (); count_on = 1; waitms (4000); count_on = 0; double el = (double) (now () - t0) / rate;
      sum[ph] = 0; for (int t = 0; t < nw; t++) sum[ph] += passes[t]; sum[ph] = sum[ph] / el; }
  never = 1; fwake (&never, 1); pthread_join (tw, NULL);
  stop = 1; for (int t = 0; t < nw; t++) pthread_join (b[t], NULL);
  out ("  2 passes a second: no timed wait %llu, %llu (after one); with one pending %llu, %llu: %+.2f%%\n", sum[0], sum[2], sum[1], sum[3],
       100.0 * ((double) (sum[1] + sum[3]) / (sum[0] + sum[2]) - 1));
  /* 3 */
  pthread_t w[4]; const char *nm = "aHbc";
  for (int i = 0; i < 4; i++) { pthread_create (&w[i], &aw, waiter, (void *) (intptr_t) nm[i]); while (asleep < i + 1) ; waitms (20); }
  for (int i = 0; i < 4; i++) { fwake (&gate, 1); waitms (20); }
  for (int i = 0; i < 4; i++) pthread_join (w[i], NULL);
  out ("  3 wake order: %s (asleep in the order aHbc, H at +2; right: Habc)\n", (char *) order);
  /* (RISC OS on Linux: Linux wakes them, longest asleep first) */
  R m = { { 18, (unsigned) "IXSupport" } }; __asm__ volatile ("" ::: "r4", "r5"); SVC (0x2001E, &m); __asm__ volatile ("" ::: "r4", "r5");
  if (ver >= 118 && strcmp ((char *) order, m.v ? "Habc" : "aHbc")) fail = 1;
  /* 4 */
  strcpy (fname, "<Wimp$ScrapDir>.t48tmp"); FILE *f = fopen ("/<Wimp$ScrapDir>/t48tmp", "w"); if (f) { fputc ('x', f); fclose (f); }
  pthread_create (&h, &aw, bget, 0); pthread_join (h, NULL);
  out ("  4 OS_BGet on a worker: C %d for a byte, %d at the end of the file (right: 0, 1)\n", bget_c2, bget_c);
  if (ver >= 118 && (bget_c2 != 0 || bget_c != 1)) fail = 1;
  remove ("/<Wimp$ScrapDir>/t48tmp");
  /* 5 */
  char *buf = malloc (0x400000 + 4096); memset (buf, 0x5A, 0x400000 + 4096);
  pthread_create (&h, &aw, cache, (void *) (((uintptr_t) buf + 4095) & ~4095)); pthread_join (h, NULL);
  int bad = 0; for (int i = 0; i < 0x400000; i++) bad += buf[i] != 0x5A;
  out ("  5 cache clean and invalidate of 4 MB on a worker: %.1f ms, %d bytes wrong\n", cache_ms, bad); if (bad) fail = 1;
  out ("%s\n", fail ? "FAIL" : "PASS"); if (res) fclose (res); return fail;
}
