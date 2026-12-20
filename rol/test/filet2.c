/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
/* filet: a worker thread reads a disc file (read() = OS_GBPB 3) for 10 s
   while its Wimp task polls; checks every byte. MWC 0.46 should serve the
   reads in any task's turn ("served in another task's turn" in *MWCInfo). */
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <time.h>
#include <sys/mman.h>
#include <kernel.h>
#include <swis.h>

#define SZ (1024 * 1024)
static const char *path;
static volatile int done, reads, bad;

static void *
worker (void *a)
{
  int fd = open (path, O_RDONLY);
  if (fd < 0) { bad = -1; done = 1; return a; }
  unsigned char *buf = mmap (0, 4096, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0);
  time_t t0 = time (NULL);
  unsigned pos = 0;
  while (time (NULL) - t0 < 10)
    {
      pos = (pos + 7 * 4096) % SZ;
      if (lseek (fd, pos, SEEK_SET) != (off_t) pos || read (fd, buf, 4096) != 4096)
	{ bad++; continue; }
      for (int i = 0; i < 4096; i += 97)
	if (buf[i] != (unsigned char) ((pos + i) * 13))
	  { bad++; break; }
      reads++;
    }
  close (fd);
  done = 1;
  return a;
}

int
main (int argc, char **argv)
{
  path = argc > 1 ? argv[1] : "<Wimp$ScrapDir>.filet";
  FILE *f = fopen (path, "wb");
  for (unsigned i = 0; i < SZ; i++)
    fputc ((unsigned char) (i * 13), f);
  fclose (f);
  pthread_t t;
  pthread_create (&t, NULL, worker, NULL);
  int polls = 0;
  pthread_join (t, NULL);
  FILE *o = fopen (argc > 2 ? argv[2] : "<Wimp$ScrapDir>.filetout", "w");
  fprintf (o, "filet: %d reads of 4 KB in 10 s, %d wrong, %d polls: %s\n", reads, bad, polls,
	  reads > 0 && bad == 0 ? "PASS" : "FAIL");
  fclose (o);
  remove (path);
  return 0;
}
