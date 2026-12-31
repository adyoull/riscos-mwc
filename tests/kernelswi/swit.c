/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
/* mwcj_kernel_swi and mwcj_kernel_swi_c against what the C library's own give, on core 0 and on MWC's worker cores */
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <kernel.h>
#include "mwcjobs.h"
static int file, bad, lock; static struct { int errnum; char text[64]; } want; static int got[64], core[64];
static int one (void)
{
  _kernel_swi_regs in, out, was; _kernel_oserror *e; int c, w = 0;
  memset (&in, 0, sizeof in); in.r[0] = 5; in.r[7] = 77; was = in;
  e = mwcj_kernel_swi (0x42, &in, &out);			/* OS_ReadMonotonicTime */
  if (e || memcmp (&in, &was, sizeof in) || out.r[7] != 77 || out.r[0] < 1) w |= 1;
  in.r[0] = (int) "MWCJobs$NotThere"; in.r[1] = 0; in.r[2] = 0; in.r[3] = 0; in.r[4] = 3; was = in;
  e = mwcj_kernel_swi (0x23, &in, &out);			/* OS_ReadVarVal: not found */
  if (!e || e->errnum != want.errnum || strcmp (e->errmess, want.text) || memcmp (&in, &was, sizeof in)) w |= 2;
  e = mwcj_kernel_swi (0x23 | _kernel_NONX, &in, &in);
  if (!e || e->errnum != want.errnum) w |= 4;
  mwcj_lock (&lock);						/* (they share the file's pointer) */
  in.r[0] = 1; in.r[1] = file; in.r[2] = 2; e = mwcj_kernel_swi (0x09, &in, &out); if (e) w |= 128;
  c = 7; e = mwcj_kernel_swi_c (0x0A, &in, &out, &c);		/* OS_BGet at the end of a file: C set */
  if (e || c != 1) w |= 8;
  in.r[0] = 1; in.r[2] = 1; e = mwcj_kernel_swi (0x09, &in, &out); if (e) w |= 128;
  c = 7; e = mwcj_kernel_swi_c (0x0A, &in, &out, &c);		/* and of a byte: C clear */
  if (e || c != 0 || out.r[0] != 'b') w |= 16;
  mwcj_unlock (&lock);
  return w;
}
static void job (void *a, int i) { int r[10] = { 0 }; (void) a; got[i] = one () + 1024;
  core[i] = mwcj_swi (0x5B159, r) ? -1 : r[0]; }		/* MWC_CurrentCore */
/* swit <a file to make> */
int main (int argc, char **argv)
{
  _kernel_swi_regs r; _kernel_oserror *e; mwcj_job *j; int i, c; FILE *f;
  if (argc < 2 || !(f = fopen (argv[1], "w"))) { puts ("swit <a file to make>"); return 1; }
  fputs ("ab", f); fclose (f);
  r.r[0] = 0x43; r.r[1] = (int) argv[1]; e = _kernel_swi (0x0D, &r, &r); if (e) { puts (e->errmess); return 1; }
  file = r.r[0];
  for (i = 0; i < 3; i++)						/* the C library's own: a, b, then C at the end */
    { r.r[1] = file; e = _kernel_swi_c (0x0A, &r, &r, &c); if (e || c != (i == 2) || (i < 2 && r.r[0] != 'a' + i)) bad |= 32; }
  r.r[0] = (int) "MWCJobs$NotThere"; r.r[1] = r.r[2] = r.r[3] = 0; r.r[4] = 3; e = _kernel_swi (0x23, &r, &r);
  if (!e) { puts ("no error from the C library's own?"); return 1; }
  want.errnum = e->errnum; strcpy (want.text, e->errmess);
  printf ("the error: %x %s\n", want.errnum, want.text); mwcj_cores ();
  i = one (); printf ("core 0: %s (%d)\n", i ? "WRONG" : "right", i); bad |= i;
  printf ("worker cores: %d\n", mwcj_cores ());
  if (mwcj_cores ())
    {
      j = mwcj_start (job, 0, 64, 0); while ((i = mwcj_poll (j, 0)) > 0) ;
      mwcj_end (j); if (i) bad |= 64; for (i = c = 0; i < 64; i++) { c |= got[i] ^ 1024; if (core[i] < 1) c |= 256; }
      printf ("on them: %s (%d)\n", c ? "WRONG" : "right", c); bad |= c;
    }
  else puts ("(no MWC: worker cores not tested)");
  r.r[0] = 0; r.r[1] = file; _kernel_swi (0x0D, &r, &r); remove (argv[1]);
  puts (bad ? "FAILED" : "passed"); return bad != 0;
}
