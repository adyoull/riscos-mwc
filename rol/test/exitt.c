/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
/* exitt: does a task with MWC loaded end when a thread calls _exit?
   exitt w : Wimp task, a pthread calls _exit
   exitt m : Wimp task, main calls exit after making a thread
   exitt c : no Wimp task, a pthread calls _exit */
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <sched.h>
#include <time.h>
#include <kernel.h>
#include <swis.h>

static void *
thr (void *a)
{
  printf ("thread: running, _exit now\n");
  fflush (stdout);
  _exit (0);
  return a;
}

/* q: big blocks (UnixLib maps 64K and over in PMP areas). The worker
   allocates and checks its own; and checks blocks core 0 allocates (and
   frees, so their addresses are used again) and hands over. */
static volatile unsigned char *volatile handed;
static volatile int handed_n, handed_done, bad;

static void *
thrq (void *a)
{
  for (int i = 1; handed_n >= 0; i++)
    {
      if (i > 150)
	i = 150;
      unsigned char *p = malloc (300 * 1024 + i * 4096);
      if (!p) { bad++; break; }
      for (int k = 0; k < 300 * 1024; k += 512) p[k] = (unsigned char) (i + k / 512);
      for (int k = 0; k < 300 * 1024; k += 512)
	if (p[k] != (unsigned char) (i + k / 512)) { bad++; break; }
      free (p);
      while (handed)
	{
	  int n = handed_n;
	  for (int k = 0; k < 200 * 1024; k += 512)
	    if (handed[k] != (unsigned char) (n * 3 + k / 512)) { bad += 1000; break; }
	  handed = 0;
	  handed_done = n;
	}
    }
  return a;
}

/* b: a worker that maps and unmaps big blocks and reads the time for
   ~10 s while its task polls the Wimp (so other tasks get turns) */
static volatile int b_done, b_iters;
static void *
thrb (void *a)
{
  time_t t0 = time (NULL);
  while (time (NULL) - t0 < 10)
    {
      char *p = malloc (256 * 1024);
      if (p) { p[0] = 1; p[200000] = 2; }
      free (p);
      _swix (OS_ReadMonotonicTime, 0);
      b_iters++;
    }
  b_done = 1;
  return a;
}

/* f: like Strada's pump: the task waits in Wimp_Poll with null events
   masked, on MWC's forward word as its poll word; its worker makes SWIs
   that need the task's turn (OS_Byte) for ~10 s */
static volatile int f_done, f_iters;
static void *
thrf (void *a)
{
  time_t t0 = time (NULL);
  while (time (NULL) - t0 < 10)
    {
      _swix (OS_Byte, _INR (0, 1), 0, 1);
      f_iters++;
    }
  f_done = 1;
  return a;
}

static void *
thr2 (void *a)
{
  return a;
}

int
main (int argc, char **argv)
{
  char m = argc > 1 ? argv[1][0] : 'w';
  int task = 0;
  if (m != 'c')
    {
      int msgs = 0;
      _swix (Wimp_Initialise, _INR (0, 3) | _OUT (1), 310, 0x4B534154,
	     "exitt", &msgs, &task);
      printf ("task &%x\n", task);
    }
  pthread_t t;
  if (m == 'f')
    {
      volatile unsigned *word = 0;
      _swix (OS_Module, _IN (0) | _IN (3) | _OUT (2), 6, 16, &word);
      *word = 0;
      int fe = _swix (0x5B158 /* MWC_SetForwardWord */, _IN (0), word) != NULL;
      int e = pthread_create (&t, NULL, thrf, NULL);
      int blk[64], polls = 0, wakes = 0;
      while (!f_done)
	{
	  int code = 0;
	  _swix (Wimp_Poll, _INR (0, 1) | _IN (3) | _OUT (0),
		 1 | (1 << 22), blk, word, &code);
	  polls++;
	  if (code == 13)
	    {
	      wakes++;
	      *word = 0;
	    }
	}
      pthread_join (t, NULL);
      _swix (0x5B158, _IN (0), 0);
      printf ("f: thread %d (forward word %s), %d SWIs in 10 s, %d polls, %d poll-word wakes\n",
	      e, fe ? "refused" : "set", f_iters, polls, wakes);
      fflush (stdout);
      return 0;
    }
  if (m == 'b')
    {
      int e = pthread_create (&t, NULL, thrb, NULL);
      int blk[64], polls = 0;
      while (!b_done)
	{
	  int code = 0;
	  _swix (Wimp_Poll, _INR (0, 1) | _OUT (0), 0, blk, &code);
	  polls++;
	}
      pthread_join (t, NULL);
      printf ("b: thread %d, %d rounds in 10 s, %d polls\n", e, b_iters, polls);
      fflush (stdout);
      return 0;
    }
  if (m == 'e')
    {				/* a thread that ends; big blocks; then _exit on core 0 */
      int e = pthread_create (&t, NULL, thr2, NULL);
      pthread_join (t, NULL);
      void *keep[12];
      for (int i = 0; i < 12; i++)
	{
	  keep[i] = malloc (256 * 1024);
	  if (keep[i]) ((char *) keep[i])[100] = 1;
	}
      printf ("e: thread %d ended, blocks made; _exit on core 0\n", e);
      fflush (stdout);
      _exit (0);
    }
  if (m == 'q')
    {
      int e = pthread_create (&t, NULL, thrq, NULL);
      printf ("pthread_create %d\n", e);
      fflush (stdout);
      for (int n = 1; n <= 60; n++)
	{
	  unsigned char *p = malloc (200 * 1024 + (n % 7) * 8192);
	  for (int k = 0; k < 200 * 1024; k += 512) p[k] = (unsigned char) (n * 3 + k / 512);
	  handed_n = n;
	  handed = p;
	  while (handed_done != n && handed)
	    sched_yield ();
	  int spins = 0;
	  while (handed && spins++ < 2000000) ;
	  free (p);
	}
      handed_n = -1;
      pthread_join (t, NULL);
      printf ("q: handed checked to %d, bad %d -> %s\n", handed_done, bad, bad ? "FAIL" : "pass");
      return 0;
    }
  int e = pthread_create (&t, NULL, (m == 'm' || m == 's' || m == 'p') ? thr2 : thr, NULL);
  printf ("pthread_create %d\n", e);
  fflush (stdout);
  if (m == 'p' && argc > 2)
    {					/* run a child that's a Wimp task too */
      pthread_join (t, NULL);
      printf ("parent: running %s\n", argv[2]);
      fflush (stdout);
      int rc = system (argv[2]);
      printf ("parent: child gave %d\n", rc);
      fflush (stdout);
      m = 's';
    }
  if (m == 's')
    {					/* stay: poll, with a helper */
      int blk[64];
      for (;;)
	{
	  int code = 0;
	  _swix (Wimp_Poll, _INR (0, 1) | _OUT (0), 0, blk, &code);
	  if (code == 17 && blk[4] == 0)
	    exit (0);			/* Message_Quit */
	}
    }
  if (m == 'm')
    {
      pthread_join (t, NULL);
      printf ("main: exit\n");
      exit (0);
    }
  for (;;)
    sleep (1);
}
