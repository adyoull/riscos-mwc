/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
/* MWCTest47 probe: each of 9 aux threads sets its own priority (r0 = 0) and reads it back. probe [results] */
#include <stdio.h>
#include <pthread.h>
#define SWI_SETPRI 0x5B15C
static volatile int got[9], err[9], done[9];
static const int vals[9] = { 15, 2, 1, 0, -1, -2, -3, -8, -16 };
static int setpri (int handle, int p, int *old)
{
  register int r0 __asm__ ("r0") = handle;
  register int r1 __asm__ ("r1") = p;
  int v;
  __asm__ volatile ("svc %3\n\tmovvs %2, #1\n\tmovvc %2, #0"
                    : "+r" (r0), "+r" (r1), "=r" (v) : "i" (SWI_SETPRI | 0x20000) : "lr", "cc", "memory");
  if (v) return -1;
  *old = r0; return 0;
}
static void *w (void *p)
{
  int t = (int) p, o, n;
  err[t] = setpri (0, vals[t], &o);
  if (setpri (0, (int) 0x80000000, &n)) n = 999;
  got[t] = n; done[t] = 1; return NULL;
}
int main (int argc, char **argv)
{
  FILE *f = argc > 1 ? fopen (argv[1], "w") : stdout;
  pthread_t th[9]; pthread_attr_t a; pthread_attr_init (&a); pthread_attr_setmwc_np (&a, 1);
  for (int t = 0; t < 9; t++) pthread_create (&th[t], &a, w, (void *) t);
  for (int t = 0; t < 9; t++) pthread_join (th[t], NULL);
  for (int t = 0; t < 9; t++) fprintf (f, "set %d: %s, reads %d\n", vals[t], err[t] ? "refused" : "ok", got[t]);
  fclose (f); return 0;
}
