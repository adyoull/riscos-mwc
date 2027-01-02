/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
/* sfptest: which of apcs_softpcs' functions work in an MWCJobs job? Each works out N
   answers on core 0, then on the worker cores, and the two are compared to the bit.
   Then a Mandelbrot set in plain C doubles, for the speed. sfptest [log]
   Built with the DDE: cc -apcs 3/32bit/softfp -c99 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include "kernel.h"
#include "apcs_softpcs.h"
#include "mwcjobs.h"

#define ITEMS 48
#define PER 200
#define N (ITEMS * PER)
static double x[N], y[N], a0[N], a1[N];
static double *ans;

static int now (void) { _kernel_swi_regs r; _kernel_swi (0x42, &r, &r); return r.r[0]; }

#define F(name, expr) static void name (void *arg, int it) \
  { int i, e = (it + 1) * PER; (void) arg; for (i = it * PER; i < e; i++) ans[i] = expr; }
#define X x[i]
#define Y y[i]
F (t_add, X + Y)
F (t_sub, X - Y)
F (t_mul, X * Y)
F (t_div, X / Y)
F (t_cmp, (X < Y ? 1.0 : 2.0) + (X == Y ? 4.0 : 8.0) + (X >= Y ? 16.0 : 32.0))
F (t_int, (double) (int) (X * 1000.0))
F (t_uns, (double) (unsigned int) (Y * 1000.0))
F (t_float, (double) ((float) X * (float) Y + (float) X / (float) Y))
F (t_fabs, fabs (X))
F (t_sqrt, sqrt (Y))
F (t_ceil, ceil (X))
F (t_floor, floor (X))
F (t_fmod, fmod (X, Y))
F (t_exp, exp (X / 8.0))
F (t_log, log (Y))
F (t_log10, log10 (Y))
F (t_pow, pow (Y, X / 16.0))
F (t_sin, sin (X))
F (t_cos, cos (X))
F (t_tan, tan (X))
F (t_asin, asin (X / 64.0))
F (t_acos, acos (X / 64.0))
F (t_atan, atan (X))
F (t_atan2, atan2 (X, Y))
F (t_hypot, hypot (X, Y))
F (t_trunc, trunc (X))
F (t_round, round (X))
F (t_fmax, fmax (X, Y))
F (t_fma, fma (X, Y, X))
F (t_log2, log2 (Y))
F (t_cbrt, cbrt (X))
F (t_cosh, cosh (X / 16.0))
F (t_sinh, sinh (X / 16.0))
F (t_tanh, tanh (X / 16.0))
F (t_i64, (double) ((long long) (int) (X * 1000.0) * 3))
F (t_lrint, (double) lrint (X))
F (t_remainder, remainder (X, Y))
F (t_exp2, exp2 (X / 8.0))

static const struct { const char *n; mwcj_function *f; } tests[] =
{ { "+", t_add }, { "-", t_sub }, { "*", t_mul }, { "/", t_div }, { "compare", t_cmp }, { "to and from int", t_int },
  { "to and from unsigned", t_uns }, { "float sums", t_float }, { "fabs", t_fabs }, { "sqrt", t_sqrt }, { "ceil", t_ceil },
  { "floor", t_floor }, { "fmod", t_fmod }, { "exp", t_exp }, { "log", t_log }, { "log10", t_log10 }, { "pow", t_pow },
  { "sin", t_sin }, { "cos", t_cos }, { "tan", t_tan }, { "asin", t_asin }, { "acos", t_acos }, { "atan", t_atan },
  { "atan2", t_atan2 }, { "hypot", t_hypot }, { "trunc", t_trunc }, { "round", t_round }, { "fmax", t_fmax }, { "fma", t_fma },
  { "log2", t_log2 }, { "cbrt", t_cbrt }, { "cosh", t_cosh }, { "sinh", t_sinh }, { "tanh", t_tanh },
  { "from long long", t_i64 }, { "lrint", t_lrint }, { "remainder", t_remainder }, { "exp2", t_exp2 } };

/* the speed: the same loop as MWCJobs' VFP example, in C */
#define W 640
#define H 480
static int *counts;
static void row (void *arg, int yy)
{
  int *p = counts + yy * W, xx, n; double cr, ci = 1.125 - yy * 0.0046875, zr, zi, a, b; (void) arg;
  for (xx = 0; xx < W; xx++)
    {
      cr = -2.25 + xx * 0.0046875;
      for (zr = cr, zi = ci, n = 0; n < 200; n++)
	{ a = zr * zr; b = zi * zi; if (a + b > 4.0) break; zi = 2 * zr * zi + ci; zr = a - b + cr; }
      p[xx] = n;
    }
}

static int run (mwcj_function *f, int items, int how, int *cs)
{
  int left, t = now (); mwcj_job *j = mwcj_start (f, 0, items, how);
  if (!j) return -2;
  while ((left = mwcj_poll (j, 5)) > 0) if (now () - t > 6000) { left = -3; break; }
  mwcj_end (j); *cs = now () - t; return left;
}

int main (int argc, char **argv)
{
  FILE *o = argc > 1 ? fopen (argv[1], "w") : stdout; int i, k, t, bad = 0, r; unsigned int has; int *first;
  if (!o) return 1;
  has = apcs_softpcs_initialise (0);
  fprintf (o, "apcs_softpcs: %#x (1 VFP, 2 VFPSupport's functions); worker cores: %d\n", has, mwcj_cores ()); fflush (o);
  if (!(has & 1) || !mwcj_cores ()) return 1;
  for (i = 0; i < N; i++) { x[i] = (i - N / 2) * 0.01303 + 0.0001; y[i] = 0.013 + (i * 7919 % N) * 0.0171; }
  for (k = 0; k < (int) (sizeof tests / sizeof tests[0]); k++)
    {
      int c0, c1, d = 0, w = -1; double v0, v1;
      memset (a0, 0x55, sizeof a0); memset (a1, 0x55, sizeof a1);
      fprintf (o, "%-21s ", tests[k].n); fflush (o);
      ans = a0; run (tests[k].f, ITEMS, MWCJ_CORE0, &c0);
      ans = a1; r = run (tests[k].f, ITEMS, 0, &c1);
      for (i = 0; i < N; i++) if (memcmp (&a0[i], &a1[i], 8)) { d++; if (w < 0) w = i; }
      if (r) { fprintf (o, "STOPPED ON A WORKER (%d)\n", r); bad++; }
      else if (d) { v0 = a0[w]; v1 = a1[w]; fprintf (o, "DIFFERS in %d of %d: %.17g, %.17g\n", d, N, v0, v1); bad++; }
      else fprintf (o, "same, %d answers (first %.6g, last %.6g)\n", N, a0[0], a0[N - 1]);
      fflush (o);
    }
  counts = malloc (W * H * 4); first = malloc (W * H * 4);
  if (counts && first)
    {
      run (row, H, MWCJ_CORE0, &t); memcpy (first, counts, W * H * 4); fprintf (o, "Mandelbrot in C doubles: core 0 %d cs", t); fflush (o);
      memset (counts, 0, W * H * 4); r = run (row, H, 0, &t);
      fprintf (o, ", workers %d cs, %s\n", t, r ? "STOPPED" : memcmp (first, counts, W * H * 4) ? "DIFFERS" : "same picture");
    }
  fprintf (o, "%d of %d not usable on a worker\ndone\n", bad, k);
  if (o != stdout) fclose (o);
  apcs_softpcs_finalise ();
  return 0;
}
