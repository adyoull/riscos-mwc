/* primes: an MWC example. Counts the primes below a limit on every core.
   Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

   arm-riscos-gnueabihf-gcc -O2 -static primes.c -o primes -lpthread
   (then elf2aif, as for any crossdev program)

   It gives the same answer with or without MWC. Primes$NoMWC keeps every
   thread on core 0. */
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <unistd.h>

/* UnixLib 5.0.3.13 and later; weak, so that an older one still links */
extern int pthread_mwc_default_np (int on) __attribute__ ((weak));

#define LIMIT 3000000
#define PIECE 10000

static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static int next_piece, total;			/* under the lock */

static int cores (void)
{
  long n;
  if (getenv ("Primes$NoMWC") || !pthread_mwc_default_np || pthread_mwc_default_np (1))
    return 1;					/* every thread on core 0 */
  n = sysconf (_SC_NPROCESSORS_ONLN);		/* ask after the call above */
  return n > 1 ? (int) n - 1 : 1;		/* one thread for each worker core */
}

static int is_prime (unsigned int n)
{
  unsigned int d;
  if (n < 2 || (n > 2 && !(n & 1))) return 0;
  for (d = 3; d * d <= n; d += 2) if (n % d == 0) return 0;
  return 1;
}

static void *worker (void *arg)
{
  int first, i, found;
  (void) arg;
  for (;;)
    {
      pthread_mutex_lock (&lock);		/* take the next piece */
      first = next_piece; next_piece += PIECE;
      pthread_mutex_unlock (&lock);
      if (first >= LIMIT) return NULL;
      for (found = 0, i = first; i < first + PIECE && i < LIMIT; i++)
	found += is_prime (i);			/* the work: no lock, no SWIs */
      pthread_mutex_lock (&lock);
      total += found;
      pthread_mutex_unlock (&lock);
    }
}

int main (void)
{
  pthread_t th[16];
  struct timespec a, b;
  int n = cores (), made = 0, i;
  if (n > 16) n = 16;
  clock_gettime (CLOCK_MONOTONIC, &a);
  for (i = 0; i < n; i++)
    if (pthread_create (&th[made], NULL, worker, NULL) == 0)
      made++;
  if (!made) worker (NULL);			/* no threads to be had: do it here */
  for (i = 0; i < made; i++) pthread_join (th[i], NULL);
  clock_gettime (CLOCK_MONOTONIC, &b);
  printf ("%d primes below %d, %d thread%s, %.2f s\n", total, LIMIT, made, made == 1 ? "" : "s",
	  (b.tv_sec - a.tv_sec) + (b.tv_nsec - a.tv_nsec) / 1e9);
  return 0;
}
