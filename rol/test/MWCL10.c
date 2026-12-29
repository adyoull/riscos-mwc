/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
/* MWCL10: a program with UnixLib threads on MWC quits while they do things.
   mwcl10 log flags n   n threads of each kind; UnixLib$MWC 1 (and UnixLib$MWCFaults 1 for F G R r) set first
   how it quits: w Wimp task  c Wimp_CloseDown first  t another thread calls exit  _ _exit instead  d detached threads
   kinds: f cond_wait  T timed waits  b busy  s usleep  p poll on a pipe  P OS_Byte all the time
     m malloc and free of big blocks  M mmap and munmap  h small blocks  S sockets  o file opens
     F G faults, handled on the thread  R mprotect  r reads the page that R changes
   UnixLib 5.0.3.22-rc1 fails wm (a freeze) and wtb, wts (core 0 runs wild).
   Convert with elf2aif -e: without -e no stack can grow, and it ends in "recursion of signal SIGSEGV". */
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <signal.h>
#include <time.h>
#include <poll.h>
#include <errno.h>
#include <sys/mman.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <kernel.h>
#include <swis.h>
static pthread_mutex_t mu = PTHREAD_MUTEX_INITIALIZER, mu2 = PTHREAD_MUTEX_INITIALIZER; static pthread_cond_t co = PTHREAD_COND_INITIALIZER;
static volatile int up; static char kind[64]; static int pfd[2]; static volatile unsigned cnt[64];
static volatile unsigned faults; static char *page;
#ifndef NOMS
int __unixlib_mmap_stacks = 1;
#endif
static void onseg (int s, siginfo_t *i, void *c) { ((unsigned *) c)[15] += 4; __sync_fetch_and_add (&faults, 1); }
static void *thr (void *a)
{
  int k = (int) a; char b[600]; __sync_fetch_and_add (&up, 1);
  for (;;)
    { cnt[k]++;
      switch (kind[k]) {
      case 'f': pthread_mutex_lock (&mu); pthread_cond_wait (&co, &mu); pthread_mutex_unlock (&mu); break;
      case 'T': { struct timespec t; clock_gettime (CLOCK_REALTIME, &t); t.tv_nsec += 3000000; if (t.tv_nsec >= 1000000000) t.tv_nsec -= 1000000000, t.tv_sec++;
		  pthread_mutex_lock (&mu2); pthread_cond_timedwait (&co, &mu2, &t); pthread_mutex_unlock (&mu2); break; }
      case 'b': for (volatile int i = 0; i < 100000; i++) ; break;
      case 's': usleep (2000); break;
      case 'p': { struct pollfd q = { pfd[0], POLLIN, 0 }; poll (&q, 1, 1000); break; }
      case 'P': _swix (OS_Byte, _INR (0, 1), 0, 1); break;
      case 'm': { char *volatile p = malloc (300000); if (p) p[0] = p[250000] = 1; free (p); break; }
      case 'M': { char *p = mmap (0, 1 << 20, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0); if (p != MAP_FAILED) { p[5000] = 1; munmap (p, 1 << 20); } break; }
      case 'h': { void *volatile p[20]; for (int i = 0; i < 20; i++) p[i] = malloc (50 + i * 37); for (int i = 0; i < 20; i++) free (p[i]); break; }
      case 'S': { int s = socket (AF_INET, SOCK_DGRAM, 0); struct sockaddr_in ad; memset (&ad, 0, sizeof ad); ad.sin_family = AF_INET; ad.sin_addr.s_addr = htonl (INADDR_LOOPBACK);
		  if (s < 0 || bind (s, (void *) &ad, sizeof ad)) { usleep (10000); if (s >= 0) close (s); break; } struct pollfd q = { s, POLLIN, 0 }; poll (&q, 1, 500); close (s); break; }
      case 'F': { unsigned v; __asm__ volatile ("ldr %0, [%1]" : "=r" (v) : "r" (page) : "memory"); break; }
      case 'G': { unsigned v; __asm__ volatile ("ldr %0, [%1]" : "=r" (v) : "r" (0xFFFFFFFC) : "memory"); break; }
      case 'R': mprotect (page + 8192, 4096, cnt[k] & 1 ? PROT_NONE : PROT_READ | PROT_WRITE); break;
      case 'r': { unsigned v; __asm__ volatile ("ldr %0, [%1]" : "=r" (v) : "r" (page + 8192) : "memory"); break; }
      case 'o': { FILE *f = fopen ("IXFS:$.riscos.HardDisc4.qt.go", "r"); if (f) { fread (b, 1, 100, f); fclose (f); } break; }
      } }
}
static FILE *lg; static int under;
static void *ender (void *a) { usleep (200000); if (under) _exit (0); exit (0); return a; }
static void bye (void) { }
int main (int argc, char **argv)
{
  const char *a = argv[2]; int n = argc > 3 ? atoi (argv[3]) : 2, c = 0; static int blk[64], msgs[1], task; pthread_t t; pthread_attr_t at;
  lg = fopen (argv[1], "w"); atexit (bye); pipe (pfd); under = strchr (a, '_') != 0;
  if (strchr (a, 'w')) _swix (Wimp_Initialise, _INR (0, 3) | _OUT (1), 310, 0x4B534154, "MWCL10", msgs, &task);
  page = mmap (0, 16384, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0); mprotect (page, 4096, PROT_NONE);
  if (strpbrk (a, "FGRr")) { struct sigaction sa; memset (&sa, 0, sizeof sa); sa.sa_sigaction = onseg; sa.sa_flags = SA_SIGINFO; sigaction (SIGSEGV, &sa, 0); sigaction (SIGBUS, &sa, 0); }
  pthread_attr_init (&at); if (strchr (a, 'd')) pthread_attr_setdetachstate (&at, PTHREAD_CREATE_DETACHED);
  for (const char *q = a; *q; q++) if (strchr ("fTbspPmMhSoFGRr", *q)) for (int i = 0; i < n && c < 60; i++) { kind[c] = *q; int e = pthread_create (&t, &at, thr, (void *) c); if (e) fprintf (lg, "create %d: %d\n", c, e); else c++; }
  int t0, t1; _swix (OS_ReadMonotonicTime, _OUT (0), &t0);
  do { if (task) _swix (Wimp_PollIdle, _INR (0, 2), 0, blk, 0); else usleep (1000); _swix (OS_ReadMonotonicTime, _OUT (0), &t1); } while (t1 - t0 < 200);
  fprintf (lg, "%s: %d of %d up, counts", a, up, c); for (int i = 0; i < c; i++) fprintf (lg, " %c%u", kind[i], cnt[i]);
  char v[100] = "?"; _kernel_swi_regs r = { { 0 } }; int e = _kernel_swi (0x5B140, &r, &r) != 0; fprintf (lg, "; MWC %d v %d faults %u\nquitting\n", r.r[0], e, faults); fclose (lg); (void) v;
  if (strchr (a, 'c')) _swix (Wimp_CloseDown, _INR (0, 1), task, 0x4B534154);
  if (strchr (a, 't')) { pthread_create (&t, 0, ender, 0); for (;;) { if (task && !strchr (a, 'c')) _swix (Wimp_PollIdle, _INR (0, 2), 0, blk, 0); else usleep (1000); } }
  if (under) _exit (0);
  return 0;
}
