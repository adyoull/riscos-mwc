/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
/* fres: MWC level 14 (0.45): faults handed to the faulting thread and resumed.
   An aux thread on a worker core faults N times each way (a load from
   0xFFFFFFFC, as OpenJDK's null check; an undefined instruction); the
   handler (MWC_SetFaultEntry) checks the block, sets r1 and D0 in it, moves
   the pc on, and resumes (MWC_ResumeContext). The thread checks r1, D0 and
   that D8 (which the handler changes live) came back as it was.
   fres [n] -> PASS/FAIL. */
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <kernel.h>
#include <swis.h>
extern int pthread_attr_setmwc_np (pthread_attr_t *, int);
#define MWC_SetFaultEntry 0x5B15A
#define MWC_ResumeContext 0x5B15B
#define MWC_CurrentCore   0x5B159

static volatile unsigned seen, bad, kinds[8], lastfsr, lastfar;
static volatile unsigned onworker;

void fhandler (unsigned *b);
void fentry (void);
__asm__ (
"	.text\n"
"	.global fentry\n"
"fentry:\n"
"	mov	r4, r0\n"
"	bl	fhandler\n"
"	mov	r0, r4\n"
"	swi	0x7B15B\n"			/* XMWC_ResumeContext (ROOL chunk &5B140) */
"	mov	r0, #0\n"
"	swi	0x7B142\n"			/* (it failed) XMWC_ThreadExit */
);

void
fhandler (unsigned *b)
{
  unsigned kind = b[0], fpc = b[3], pc = b[4 + 15];
  seen++;
  if (kind < 8)
    kinds[kind]++;
  lastfsr = b[1];
  lastfar = b[2];
  if (fpc != pc || (kind != 1 && kind != 4))
    bad++;
  if (kind == 4 && b[2] != 0xFFFFFFFCu)
    bad++;
  b[4 + 1] = 0xABCD0000u | kind;	/* r1 */
  b[4 + 15] = pc + 4;			/* past it */
  b[22] = 0;				/* D0 = 2.0 */
  b[23] = 0x40000000u;
  __asm__ volatile ("vmov.f64 d8, #-3.0" ::: "d8");	/* live D8 clobbered */
}

static int nrounds = 10000;

static void *
worker (void *arg)
{
  (void) arg;
  int errs = 0;
  _swix (MWC_CurrentCore, _OUT (0), &onworker);
  for (int i = 0; i < nrounds; i++)
    {
      unsigned r1;
      double d0, d8;
      __asm__ volatile (
	"vmov.f64 d8, #1.5\n"
	"vmov.f64 d0, #0.5\n"
	"mvn	r0, #3\n"
	"mov	r1, #0\n"
	"ldr	r1, [r0]\n"
	"mov	%0, r1\n"
	"vmov.f64 %P1, d0\n"
	"vmov.f64 %P2, d8\n"
	: "=r" (r1), "=w" (d0), "=w" (d8) : : "r0", "r1", "d0", "d8", "memory");
      if (r1 != 0xABCD0004u || d0 != 2.0 || d8 != 1.5)
	errs++;
      __asm__ volatile (
	"vmov.f64 d8, #1.5\n"
	"mov	r1, #0\n"
	".word	0xE7F000F0\n"		/* udf */
	"mov	%0, r1\n"
	"vmov.f64 %P1, d8\n"
	: "=r" (r1), "=w" (d8) : : "r1", "d8", "memory");
      if (r1 != 0xABCD0001u || d8 != 1.5)
	errs++;
    }
  return (void *) (long) errs;
}

int
main (int argc, char **argv)
{
  if (argc > 1)
    nrounds = atoi (argv[1]);
  _kernel_oserror *e = _swix (MWC_SetFaultEntry, _IN (0), (unsigned) fentry);
  if (e)
    {
      printf ("FAIL: SetFaultEntry: %s\n", e->errmess);
      return 1;
    }
  pthread_attr_t at;
  pthread_t t;
  pthread_attr_init (&at);
  pthread_attr_setmwc_np (&at, 1);
  unsigned t0 = clock ();
  pthread_create (&t, &at, worker, NULL);
  void *res;
  pthread_join (t, &res);
  unsigned cs = clock () - t0;
  int errs = (int) (long) res;
  printf ("fres: %d rounds on core %u, %u faults handled (data %u, undefined %u), "
	  "last FSR &%X FAR &%X, %u cs; wrong %d, bad blocks %u: %s\n",
	  nrounds, onworker, seen, kinds[4], kinds[1], lastfsr, lastfar, cs,
	  errs, bad,
	  errs == 0 && bad == 0 && seen == 2u * nrounds && onworker ? "PASS" : "FAIL");
  _swix (MWC_SetFaultEntry, _IN (0), 0);
  return 0;
}
