/* exitt: does a task with MWC loaded end when a thread calls _exit?
   exitt w : Wimp task, a pthread calls _exit
   exitt m : Wimp task, main calls exit after making a thread
   exitt c : no Wimp task, a pthread calls _exit */
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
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
