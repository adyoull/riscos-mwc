/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
/* the same Mandelbrot with the DDE's ordinary (FPA) doubles, on core 0 */
#include <stdio.h>
#include <stdlib.h>
#include "kernel.h"
static int now (void) { _kernel_swi_regs r; _kernel_swi (0x42, &r, &r); return r.r[0]; }
int main (int argc, char **argv)
{
  FILE *o = fopen (argc > 1 ? argv[1] : "FPAlog", "w"); int t = now (), yy, xx, n, tot = 0; double cr, ci, zr, zi, a, b;
  for (yy = 0; yy < 480; yy += 8)
    for (ci = 1.125 - yy * 0.0046875, xx = 0; xx < 640; xx++)
      {
        cr = -2.25 + xx * 0.0046875;
        for (zr = cr, zi = ci, n = 0; n < 200; n++)
          { a = zr * zr; b = zi * zi; if (a + b > 4.0) break; zi = 2 * zr * zi + ci; zr = a - b + cr; }
        tot += n;
      }
  if (o) { fprintf (o, "FPA, one row in 8: %d cs (%d)\n", now () - t, tot); fclose (o); }
  return 0;
}
