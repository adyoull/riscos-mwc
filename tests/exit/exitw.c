/* A worker thread asks for OS_Exit: MWC must refuse it (1.19), and the
   program that core 0 is running must go on. Copyright (c) 2026 Andrew Youll. MIT licence. */
#include <stdio.h>
#include <pthread.h>
#include <kernel.h>
#include <swis.h>
#include <unistd.h>
extern int pthread_attr_setmwc_np (pthread_attr_t *, int); extern int __ul_mwc_aux_self (void);
static volatile int err[3], after, on;
static void *x (void *a) { _kernel_oserror *e; on = __ul_mwc_aux_self (); e = _swix (OS_Exit, _INR(0,2), 0, 0x58454241, 0); err[0] = e ? e->errnum : -1; e = _swix (OS_ExitAndDie, _INR(0,3), 0, 0x58454241, 0, 0); err[1] = e ? e->errnum : -1; e = _swix (OS_LeaveOS, 0); err[2] = e ? e->errnum : -1; return (void *) 77; }
static void *y (void *a) { register int r0 __asm__ ("r0") = 0; register int r1 __asm__ ("r1") = 0; register int r2 __asm__ ("r2") = 0; __asm__ volatile ("svc 0x11" : : "r" (r0), "r" (r1), "r" (r2) : "memory"); after = 1; return 0; }
int main (void) { pthread_t t; pthread_attr_t at; void *r = 0; int bad = 0; pthread_attr_init (&at); pthread_attr_setmwc_np (&at, 1); setvbuf (stdout, 0, _IONBF, 0);
  pthread_create (&t, &at, x, 0); pthread_join (t, &r); printf ("on a worker: %d; errors %x %x %x; result %d\n", on, err[0], err[1], err[2], (int) r);
  bad = !on || err[0] != 0x824411 || err[1] != 0x824411 || err[2] != 0x824411 || r != (void *) 77;
  pthread_create (&t, &at, y, 0); pthread_join (t, &r); printf ("plain OS_Exit: joined, ran on %d\n", after); bad |= after;
  printf ("exitw: %s\n", bad ? "FAIL" : "PASS"); return bad; }
