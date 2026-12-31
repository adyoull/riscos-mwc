/* RISC OS on Linux: does a worker thread see memory that core 0 mapped with a Linux call of its own, its file
   closed, as Linux3D did up to 0.08? RawMap <log> [way]. MWCJobs, GCC. Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
#include <stdio.h>
#include <string.h>
#include "kernel.h"
#include "mwcjobs.h"
#define SIZE (3 * 1024 * 1024)
static unsigned res[4], *mem; static int mode, openfd = -1, area; /* mode 0: close the file; 1: keep it open; 2: a dynamic area over it */
static int lsys (int nr, unsigned a, unsigned b, unsigned c, unsigned d, unsigned e, unsigned f)
{ _kernel_swi_regs r = { { a, b, c, d, e, f, 0, nr } }; return _kernel_swi (0x59EC0, &r, &r) ? -38 : r.r[0]; }
static unsigned *newmap (unsigned at, unsigned mark)
{
  int fd = lsys (385, (unsigned) "risc3d", 1, 0, 0, 0, 0), k; unsigned *p;
  if (fd < 0 || lsys (93, fd, SIZE, 0, 0, 0, 0)) return 0;
  if (mode == 2)
    { _kernel_swi_regs q = { { 0, -1, SIZE, -1, 0x80, SIZE, 0, 0, (int) "RawMap" } }; if (_kernel_swi (0x66, &q, &q)) return 0;
      area = q.r[1]; p = (unsigned *) q.r[3]; q.r[0] = 29; q.r[2] = fd; if (_kernel_swi (0x66, &q, &q)) return 0; if (q.r[3] >= 0 && q.r[3] != fd) lsys (6, q.r[3], 0, 0, 0, 0, 0); }
  else p = (unsigned *) lsys (192, at, SIZE, 3, at ? 0x11 : 1, fd, 0);
  if (mode == 0) lsys (6, fd, 0, 0, 0, 0, 0); else openfd = fd;
  if ((unsigned) p >= 0xFFFFF000u) return 0;
  for (k = 0; k < SIZE / 4; k += 1024) p[k] = mark + k; return p;
}
static void unmap (unsigned at)
{ _kernel_swi_regs q = { { 1, area } }; if (mode == 2) { _kernel_swi (0x66, &q, &q); return; } lsys (91, at, SIZE, 0, 0, 0, 0); if (mode == 1) lsys (6, openfd, 0, 0, 0, 0, 0); }
static void nothing (void *a, int i) { res[i & 3] = 0; }
static void look (void *a, int i)			/* reads, then writes, a page far into it */
{ unsigned *p = mem + 1024 * (100 + i); res[i & 3] = *p - (p - mem); p[4] = 0xC0DE0000 + i; }
static int job (mwcj_function *f, int n) { int l; mwcj_job *j = mwcj_start (f, 0, n, 0); while ((l = mwcj_poll (j, 5)) > 0) ; mwcj_end (j); return l; }
static int check (FILE *f, const char *what, unsigned mark)
{ int k, l, ok; memset (res, 0, sizeof res); l = job (look, 4); ok = l == 0; for (k = 0; k < 4; k++) ok &= res[k] == mark && mem[1024 * (100 + k) + 4] == 0xC0DE0000 + k;
  fprintf (f, "%s: %s (job %d, read %08X, wrote %08X)\n", what, ok ? "right" : "WRONG", l, res[0], mem[1024 * 100 + 4]); fflush (f); return ok; }
int main (int c, char **v)
{
  FILE *f; int ok = 1, k, same = 0; unsigned *old; _kernel_swi_regs r; unsigned at;
  if (c < 2 || !(f = fopen (v[1], "w"))) return 1;
  mode = c > 2 ? v[2][0] - '0' : 0; fprintf (f, "%d workers, way %d\n", mwcj_cores (), mode); job (nothing, 8);			/* so that there's a helper before the memory */
  if (!(mem = newmap (0, 0x11110000))) { fprintf (f, "couldn't map: not RISC OS on Linux?\n"); return 1; }
  ok &= check (f, "1. mapped after the threads' process began", 0x11110000);
  for (k = 0; k < 20; k++)
    {
      old = mem; at = (unsigned) old; unmap (at);
      memset (&r, 0, sizeof r); if (_kernel_swi (0x5B14C, &r, &r)) ok = 0;	/* MWC_Refresh */
      if (!(mem = newmap (at, 0x22220000 + (k << 16)))) { fprintf (f, "couldn't map again\n"); return 1; }
      same += mem == old;
      if (k == 0 || k == 19) ok &= check (f, "2. other memory, after MWC_Refresh", 0x22220000 + (k << 16));
      else { memset (res, 0, sizeof res); ok &= job (look, 4) == 0 && res[1] == 0x22220000 + (k << 16); }
    }
  fprintf (f, "   at the same address %d times of 20\n", same); ok &= same > 0;
  at = (unsigned) mem; unmap (at); _kernel_swi (0x5B14C, &r, &r);
  k = job (look, 1); fprintf (f, "3. unmapped: the job %s\n", k < 0 ? "stopped, as it should" : "went on: WRONG"); ok &= k < 0;
  fprintf (f, ok ? "PASS\n" : "FAIL\n"); fclose (f); return 0;
}
