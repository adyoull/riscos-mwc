/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
/* mwcb: what costs more on an MWC worker than on core 0 (ROL or native).
   Each test runs on the main thread, then in a pthread (on a worker when
   UnixLib$MWC is set and MWC is loaded). Times in ns per operation. */
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <kernel.h>
#include <swis.h>

static double now (void)
{
  struct timespec ts;
  clock_gettime (CLOCK_MONOTONIC, &ts);
  return ts.tv_sec * 1e9 + ts.tv_nsec;
}

static volatile unsigned sink;
static pthread_mutex_t mx = PTHREAD_MUTEX_INITIALIZER;

typedef struct { const char *name; int n; double ns[2]; } res;
static res R[] = {
  { "compute loop (1M adds)", 20 },
  { "clock_gettime", 20000 },
  { "OS_ReadMonotonicTime (forwarded)", 2000 },
  { "pthread_mutex lock+unlock", 200000 },
  { "malloc+free 64 bytes", 200000 },
  { "malloc+free 256 KB (PMP map/unmap)", 300 },
  { "touch 256 KB fresh block (64 pages)", 300 },
  { "OS_SynchroniseCodeAreas 4 KB", 2000 },
};
#define NT (sizeof R / sizeof R[0])

static void run (int w)
{
  for (unsigned i = 0; i < NT; i++)
    {
      int n = R[i].n;
      double t0 = now ();
      switch (i)
	{
	case 0: for (int k = 0; k < n; k++) { unsigned s = 0; for (int j = 0; j < 1000000; j++) s += j ^ k; sink = s; } break;
	case 1: for (int k = 0; k < n; k++) { struct timespec ts; clock_gettime (CLOCK_MONOTONIC, &ts); } break;
	case 2: for (int k = 0; k < n; k++) _swix (OS_ReadMonotonicTime, 0); break;
	case 3: for (int k = 0; k < n; k++) { pthread_mutex_lock (&mx); pthread_mutex_unlock (&mx); } break;
	case 4: for (int k = 0; k < n; k++) { void *p = malloc (64); sink += (unsigned) p; free (p); } break;
	case 5: for (int k = 0; k < n; k++) { char *p = malloc (256 * 1024); if (p) p[0] = 1; free (p); } break;
	case 6: for (int k = 0; k < n; k++) { char *p = malloc (256 * 1024); if (p) for (int j = 0; j < 256 * 1024; j += 4096) p[j] = 1; free (p); } break;
	case 7: { static unsigned code[1024]; for (int k = 0; k < n; k++) _swix (OS_SynchroniseCodeAreas, _INR (0, 2), 1, code, code + 1023); } break;
	}
      R[i].ns[w] = (now () - t0) / n;
    }
}

static void *thr (void *a) { run (1); return a; }

int main (void)
{
  run (0);
  pthread_t t;
  int e = pthread_create (&t, NULL, thr, NULL);
  pthread_join (t, NULL);
  printf ("mwcb (pthread_create %d)          main thread    pthread   ratio\n", e);
  for (unsigned i = 0; i < NT; i++)
    printf ("%-38s %10.0f %10.0f %6.2f\n", R[i].name, R[i].ns[0], R[i].ns[1],
	    R[i].ns[1] / (R[i].ns[0] > 0 ? R[i].ns[0] : 1));
  return 0;
}
