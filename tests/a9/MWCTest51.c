/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
/* MWCTest51: MWC 1.18 leaves file SWIs alone while its callback has
   interrupted USBDriver's wait. This program's own code is given to MWC as
   "USBDriver" for a second (in MWC's workspace: for this build only), while
   one worker thread reads a file and another reads a variable. t51 [results] */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <pthread.h>
#include <kernel.h>
#define EXT_LO (5376 + 408)
static volatile int stop; static volatile unsigned files, vars, bad;
static void *rd (void *p)
{ unsigned h = (unsigned) p; _kernel_swi_regs r; char b[16];
  while (!stop) { memset (b, 0, 16); r.r[0] = 3; r.r[1] = h; r.r[2] = (int) b; r.r[3] = 16; r.r[4] = 0; if (_kernel_swi (0x0C, &r, &r) || memcmp (b, "0123456789abcdef", 16)) bad++; files++; } return 0; }
static void *var (void *p)
{ _kernel_swi_regs r; char b[256]; (void) p;
  while (!stop) { r.r[0] = (int) "Sys$Time"; r.r[1] = (int) b; r.r[2] = 255; r.r[3] = 0; r.r[4] = 0; _kernel_swi (0x23, &r, &r); vars++; } return 0; }
static unsigned cs (void) { _kernel_swi_regs r; _kernel_swi (0x42, &r, &r); return r.r[0]; }
static void spin (int c) { unsigned t = cs (); volatile unsigned x = 1; while (cs () - t < (unsigned) c) for (int i = 0; i < 20000; i++) x = x * 1664525u + 1; }
int main (int c, char **v)
{
  FILE *res = c > 1 ? fopen (v[1], "w") : 0; _kernel_swi_regs r; char s[512];
  FILE *f = fopen ("/<Wimp$ScrapDir>/t51tmp", "w"); fputs ("0123456789abcdef", f); fclose (f);
  r.r[0] = 0x4F; r.r[1] = (int) "<Wimp$ScrapDir>.t51tmp"; r.r[2] = 0; _kernel_swi (0x0D, &r, &r); int h = r.r[0];
  r.r[0] = 18; r.r[1] = (int) "MWC"; _kernel_swi (0x1E, &r, &r); volatile unsigned *mw = (volatile unsigned *) r.r[4];
  unsigned lo = mw[EXT_LO / 4], hi = mw[EXT_LO / 4 + 1], usb[2] = { 0, 0 };
  r.r[0] = 18; r.r[1] = (int) "USBDriver"; if (!_kernel_swi (0x1E, &r, &r)) { usb[0] = r.r[3]; usb[1] = r.r[3] + ((unsigned *) r.r[3])[-1]; }
  pthread_attr_t a; pthread_attr_init (&a); pthread_attr_setmwc_np (&a, 1); pthread_t t1, t2;
  pthread_create (&t1, &a, rd, (void *) h); pthread_create (&t2, &a, var, 0); spin (20);
  unsigned f0 = files, v0 = vars; spin (100); unsigned f1 = files, v1 = vars, n0 = mw[EXT_LO / 4 + 5];
  mw[EXT_LO / 4 + 1] = 0x4000000; mw[EXT_LO / 4] = 0x8000; spin (5);
  unsigned f2 = files, v2 = vars; spin (100); unsigned f3 = files, v3 = vars, n1 = mw[EXT_LO / 4 + 5];
  mw[EXT_LO / 4] = lo; mw[EXT_LO / 4 + 1] = hi; spin (5); unsigned f4 = files, v4 = vars; spin (100); unsigned f5 = files, v5 = vars;
  stop = 1; pthread_join (t1, 0); pthread_join (t2, 0);
  r.r[0] = 0; r.r[1] = h; _kernel_swi (0x0D, &r, &r); remove ("/<Wimp$ScrapDir>/t51tmp");
  int ok = lo == usb[0] && hi == usb[1] && !bad && f1 - f0 > 50 && f3 - f2 <= 2 && v3 - v2 > 50 && f5 - f4 > 50 && n1 > n0;
  sprintf (s, "MWCTest51: USBDriver &%X-&%X, MWC has &%X-&%X\n  a second each: normal %u file reads, %u variables; 'USB waiting' %u, %u (left %u times); normal %u, %u; wrong data %u\n%s\n", usb[0], usb[1], lo, hi, f1 - f0, v1 - v0, f3 - f2, v3 - v2, n1 - n0, f5 - f4, v5 - v4, bad, ok ? "PASS" : "FAIL");
  fputs (s, stdout); if (res) { fputs (s, res); fclose (res); } return !ok;
}
