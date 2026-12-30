/* helper.c: the helper process of MWC for RISC OS on Linux. One is forked
   from RISC OS for each task with aux threads, while that task is paged in:
   it keeps the task's Wimp slot (a MAP_SHARED memfd at &8000) for good, so
   its threads see the task's memory whatever task RISC OS pages in later.
   It never makes a RISC OS SWI: its threads' SWIs come to helper_swi (the
   kernel's fast SWI entry, or SIGSYS), which answers MWC's own and a few
   others here and forwards the rest to core 0 (the RISC OS process), which
   serves them in the task's turn.
   Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
#include "mwcl.h"

ERROR_BLOCK (e_auxonly, 0x82440B, "MWC: not from an aux thread");
ERROR_BLOCK (e_nothread, 0x824408, "MWC: no such thread");
ERROR_BLOCK (e_thumb, 0x82440F, "MWC: unknown SWI");
ERROR_BLOCK (e_rctx, 0x82441A, "MWC: bad context block for ResumeContext");
ERROR_BLOCK (e_badprio, 0x824425, "MWC: a priority must be -16 to 15");
ERROR_BLOCK (e_noexit, 0x824411, "MWC: a thread can't end its own task");
ERROR_BLOCK (e_wimppoll, 0x82441B, "MWC: Wimp_Poll can't be called from a worker thread (poll from a core-0 thread)");

/* (level 14) A fault block, as native: +0 kind, +4 FSR, +8 FAR, +12 pc of the
   fault, +16 r0-r15, +80 CPSR, +84 FPSCR, +88 D0-D31.  */
#define FB_SIZE 344

#define X_BIT 0x20000u
#define V_BIT 0x10000000u


/* --- small things --------------------------------------------------------- */

static struct mthread *
self (void)
{
  int tid = lsys (NR_gettid, 0, 0, 0, 0);
  if (tid > 0)				/* (1.18: any tid, by its low bits) */
    {
      unsigned i = sh->tidx[tid & 32767];
      if (i && sh->threads[i - 1].inuse && sh->threads[i - 1].tid == tid)
	return &sh->threads[i - 1];
    }
  for (unsigned i = 0; i < MAXTHREADS; i++)
    if (sh->threads[i].inuse && sh->threads[i].tid == tid)
      return &sh->threads[i];
  return 0;
}

static void __attribute__ ((noreturn))
thread_exit_now (void)
{
  for (;;)
    lsys (NR_exit, 0, 0, 0, 0);
}

/* (1.18) This thread ends: never returns (mwcl_end, header.s: nothing is on
   its stack once its state says so) */
static void __attribute__ ((noreturn))
ended (struct mthread *t, uint32_t state)
{
  t->fwd = 0;
  t->ending = 0;			/* (1.21) killed as it was ending at a fault */
  dmb_ish ();
  mwcl_end (&t->state, state);
}

/* --- RISC OS's memory in the helper ------------------------------------------
   The helper has the task's Wimp slot (inherited at the fork) and every
   dynamic area that existed then (ROM 5.31-34 and later make them MAP_SHARED
   memfds, so the fork's copies are the same memory). An area made later
   isn't here: the first touch faults (or a futex call gets EFAULT), and we
   map it from RISC OS's file, found through /proc/<pid>/maps and
   /proc/<pid>/fd, at the same address, for its whole maximum size. Memory
   RISC OS has privately (the system heap, sparse areas, older ROMs' areas)
   can't be shared: a thread touching it faults, as it would on native if
   the memory weren't there. */

/* this process's helper record (its pid is set by core 0 after the fork) */
static struct mhelper *
my_helper (void)
{
  int pid = lsys (NR_getpid, 0, 0, 0, 0);
  for (unsigned i = 0; i < MAXHELPERS; i++)
    if (sh->helpers[i].inuse && sh->helpers[i].pid == pid)
      return &sh->helpers[i];
  return 0;
}


static unsigned
hexval (const char **p)
{
  unsigned v = 0;
  for (;;)
    {
      char c = **p;
      if (c >= '0' && c <= '9') v = v * 16 + (unsigned) (c - '0');
      else if (c >= 'a' && c <= 'f') v = v * 16 + (unsigned) (c - 'a' + 10);
      else return v;
      (*p)++;
    }
}

static int
starts (const char *s, const char *with)
{
  while (*with)
    if (*s++ != *with++)
      return 0;
  return 1;
}

/* "lo-hi perms offset dev inode   path" */
static void
parse_line (const char *q, struct mline *m)
{
  m->lo = hexval (&q); q++;
  m->hi = hexval (&q); q++;
  m->prot = (char) ((q[0] == 'r' ? 1 : 0) | (q[1] == 'w' ? 2 : 0) | (q[2] == 'x' ? 4 : 0));
  m->shared = q[3] == 's';
  q += 5;
  m->off = hexval (&q); q++;
  while (*q && *q != ' ') q++;		/* dev */
  while (*q == ' ') q++;
  uint32_t ino = 0;
  while (*q >= '0' && *q <= '9')
    ino = ino * 10 + (uint32_t) (*q++ - '0');
  m->ino = ino;
  while (*q == ' ') q++;
  m->memfd = starts (q, "/memfd:");
  m->slot = starts (q, "/memfd:Wimp Slot");
  m->mwc = starts (q, "/memfd:MWC shared");
  m->gen = starts (q, "/memfd:ROL map generation");
}

/* Call fn for each line of /proc/<pid>/maps (pid 0: self) until it returns
   nonzero; returns that, or 0, or -1 if the file can't be read. */
static void
procpath (char *b, int pid, const char *tail)
{
  const char *p = "/proc/";
  while (*p) *b++ = *p++;
  if (pid <= 0)
    { p = "self"; while (*p) *b++ = *p++; }
  else
    {
      char d[12]; int n = 0;
      for (unsigned v = (unsigned) pid; v; v /= 10) d[n++] = (char) ('0' + v % 10);
      while (n) *b++ = d[--n];
    }
  while (*tail) *b++ = *tail++;
  *b = 0;
}

int
maps_scan (int pid, int (*fn) (struct mline *, void *), void *ctx)
{
  char path[40], buf[4096];
  procpath (path, pid, "/maps");
  int fd = lsys (NR_open, (unsigned) path, 0x80000 /* O_CLOEXEC */, 0, 0);
  if (fd < 0)
    return -1;
  int res = 0, carry = 0;
  for (;;)
    {
      int n = lsys (NR_read, (unsigned) fd, (unsigned) (buf + carry),
		    sizeof buf - 1 - (unsigned) carry, 0);
      if (n <= 0)
	break;
      n += carry;
      buf[n] = 0;
      char *line = buf, *end;
      for (;;)
	{
	  end = line;
	  while (*end && *end != '\n')
	    end++;
	  if (!*end)
	    break;			/* partial line: keep it */
	  *end = 0;
	  struct mline m;
	  parse_line (line, &m);
	  if ((res = fn (&m, ctx)) != 0)
	    goto out;
	  line = end + 1;
	}
      carry = (int) (buf + n - line);
      if (carry >= (int) sizeof buf - 1)
	carry = 0;			/* a silly line: drop it */
      memmove (buf, line, (unsigned) carry);
    }
 out:
  lsys (NR_close, (unsigned) fd, 0, 0, 0);
  return res;
}

struct find { uint32_t lo, hi; struct mline m; };

static int
find_fn (struct mline *m, void *c)
{
  struct find *f = c;
  if (f->lo >= m->lo && f->hi <= m->hi && f->hi > f->lo)
    {
      f->m = *m;
      return 1;
    }
  return 0;
}

/* the fd number in RISC OS's process of the file with this inode (areas'
   are 1024 and up), or -1 */
int
ros_fd_of (uint32_t ino)
{
  char path[48], buf[1024];
  procpath (path, sh->ros_pid, "/fd");
  int dfd = lsys (NR_open, (unsigned) path, 0x4000 /* O_DIRECTORY */ | 0x80000, 0, 0);
  if (dfd < 0)
    {
      trace ("can't open ros fd dir, err", (uint32_t) dfd, 0);
      return -2;			/* (1.35) not the same as "not there" */
    }
  int found = -1, seen = 0, last = 0;
  uint32_t lastino = 0;
  for (;;)
    {
      int n = lsys (NR_getdents64, (unsigned) dfd, (unsigned) buf, sizeof buf, 0);
      if (n < 0 && found < 0)
	found = -2;			/* (1.35) couldn't look at them all */
      if (n <= 0)
	break;
      for (int o = 0; o < n && found < 0;)
	{
	  /* linux_dirent64: u64 ino, s64 off, u16 reclen, u8 type, name */
	  unsigned reclen = (unsigned char) buf[o + 16] | ((unsigned char) buf[o + 17] << 8);
	  const char *name = buf + o + 19;
	  int num = 0, ok = *name != 0;
	  for (const char *q = name; *q; q++)
	    if (*q >= '0' && *q <= '9') num = num * 10 + (*q - '0');
	    else ok = 0;
	  if (ok)
	    seen++;
	  if (ok)	/* areas are 1024 and up, unless the fd limit is lower */
	    {
	      char fp[64];
	      procpath (fp, sh->ros_pid, "/fd/");
	      char *e = fp;
	      while (*e) e++;
	      for (const char *q = name; *q;) *e++ = *q++;
	      *e = 0;
	      uint32_t st[26];		/* struct stat64 (104 bytes) */
	      last = lsys (NR_stat64, (unsigned) fp, (unsigned) st, 0, 0);
	      lastino = st[24];
	      if (last == 0 && st[24] == ino && st[25] == 0	/* st_ino at 96 (EABI stat64) */
		  && st[0] == sh->mdev)		/* (1.24) */
		found = num;
	    }
	  o += (int) reclen;
	}
      if (found >= 0)
	break;
    }
  lsys (NR_close, (unsigned) dfd, 0, 0, 0);
  if (found == -1 && !seen)
    found = -2;				/* (1.35) as above */
  if (found < 0)
    {
      trace ("fds seen / last stat", (uint32_t) seen, (uint32_t) last);
      trace ("last ino / wanted", lastino, ino);
    }
  return found;
}

/* Open RISC OS's file with this inode here; -1 if it can't be found. */
static int
stat_ino_is (int n, uint32_t ino)
{
  char fp[64], *e;
  procpath (fp, sh->ros_pid, "/fd/");
  e = fp;
  while (*e) e++;
  char d[12]; int k = 0;
  for (unsigned v = (unsigned) n; v; v /= 10) d[k++] = (char) ('0' + v % 10);
  if (!k) d[k++] = '0';
  while (k) *e++ = d[--k];
  *e = 0;
  uint32_t st[26];
  return lsys (NR_stat64, (unsigned) fp, (unsigned) st, 0, 0) == 0
	 && st[24] == ino && st[25] == 0 && st[0] == sh->mdev;
}

/* RISC OS's fd for a memory file, through a small per-helper cache (an
   fd scan stats every fd RISC OS's process has: every task's files and
   sockets) checked with one stat */
static int
ros_fd_cached (uint32_t ino)
{
  struct mhelper *h = my_helper ();
  if (h)
    for (int i = 0; i < 16; i++)
      if (h->fdc_ino[i] == ino && stat_ino_is ((int) h->fdc_fd[i], ino))
	return (int) h->fdc_fd[i];
  int n = ros_fd_of (ino);
  if (n >= 0 && h)
    {
      static const int dummy = 0;
      (void) dummy;
      int slot = (int) (ino % 16);
      h->fdc_ino[slot] = ino;
      h->fdc_fd[slot] = (uint32_t) n;
    }
  return n;
}

static int
open_ros_file (uint32_t ino)
{
  int n = ros_fd_cached (ino);
  if (n < 0)
    {
      trace ("no fd for ino", ino, 0);
      return -1;
    }
  char fp[64], *e;
  procpath (fp, sh->ros_pid, "/fd/");
  e = fp;
  while (*e) e++;
  char d[12]; int k = 0;
  for (unsigned v = (unsigned) n; v; v /= 10) d[k++] = (char) ('0' + v % 10);
  if (!k) d[k++] = '0';
  while (k) *e++ = d[--k];
  *e = 0;
  int fd = lsys (NR_open, (unsigned) fp, 2 /* O_RDWR */ | 0x80000, 0, 0);
  if (fd < 0)
    trace ("can't open fd/err", (uint32_t) n, (uint32_t) fd);
  return fd < 0 ? -1 : fd;
}

/* Map RISC OS's maps line m here, at the same place, from the same file. */
static int
map_line (struct mline *m)
{
  int fd = open_ros_file (m->ino);
  if (fd < 0)
    {
      sh->da_refused++;
      return 0;
    }
  /* RISC OS's protection: PMP pages marked unavailable are PROT_NONE */
  int a = lsys6 (m->lo, m->hi - m->lo, (unsigned) m->prot, 0x11 /* SHARED|FIXED */,
		 (unsigned) fd, m->off >> 12, NR_mmap2);
  lsys (NR_close, (unsigned) fd, 0, 0, 0);
  if ((uint32_t) a != m->lo)
    {
      trace ("map failed at/err", m->lo, (uint32_t) a);
      sh->da_refused++;
      return 0;
    }
  sh->da_maps++;
  struct mhelper *h = my_helper ();
  if (h)
    h->maps++;
  trace ("mapped lo/hi", m->lo, m->hi);
  return 1;
}

static int
ros_memory (struct mline *m)
{
  return m->shared && m->memfd && !m->slot && !m->mwc && !m->gen;
}

/* Make the memory at [lo, hi) here what it is in RISC OS. RISC OS on Linux
   (ROM 5.31-34 on) has its dynamic areas, PMP areas' pages and the RMA in
   memory files; areas made, or PMP pages mapped (OS_DynamicArea 22), since
   the helper's fork aren't here, or are something else here (RISC OS's
   inherited reservation, or a page since moved).
   3 = it's the same here already; 1 = it is now (mapped); 0 = it isn't
   RISC OS's shareable memory (a real fault); 2 = can't tell. */
static int
need (uint32_t lo, uint32_t hi)
{
  struct find own = { lo, hi, { 0 } }, ros = { lo, lo + 1, { 0 } };
  if (maps_scan (0, find_fn, &own) < 0)
    return 2;
  if (own.m.hi && own.m.shared && (own.m.slot || own.m.mwc))
    return 3;				/* the task's own slot, or ours */
  if (maps_scan (sh->ros_pid, find_fn, &ros) < 0)
    return 2;
  if (!ros.m.hi)
    return 0;				/* nothing there in RISC OS */
  if (!ros_memory (&ros.m))
    {
      if (own.m.hi && own.m.shared && own.m.memfd)
	return 0;			/* (stale: dropped at the next sync) */
      if (ros.m.shared || ros.m.memfd)
	{
	  sh->da_refused++;
	  trace ("private memory at lo/addr", ros.m.lo, lo);
	}
      return 0;
    }
  if (own.m.hi && own.m.shared && own.m.ino == ros.m.ino && own.m.prot == ros.m.prot
      && own.m.off + (lo - own.m.lo) == ros.m.off + (lo - ros.m.lo))
    return 3;
  return map_line (&ros.m);
}

/* (1.24) Is the page at A here now, with every access allowed? Two threads can
   touch a new area at the same time: one maps it, and the other, which had
   faulted already, finds it the same as RISC OS's (need: 3). That's no fault
   of its own. (All of RISC OS's memory files are mapped rwx, but for PMP pages
   marked unavailable, so going on can't fault there for ever.) */
static int
mapped_now (uint32_t a)
{
  struct find own = { a, a + 1, { 0 } };
  return maps_scan (0, find_fn, &own) == 1 && own.m.shared && own.m.memfd
	 && own.m.prot == 7;
}

/* Make every RISC OS memory-file mapping here the same as RISC OS's, or
   gone (so a touch maps it again): after a dynamic area goes, and after a
   forwarded OS_DynamicArea or OS_ChangeDynamicArea from one of this
   helper's threads (PMP pages moved by OS_DynamicArea 22, say). */
struct rl { uint32_t lo, hi, off, ino, prot; };
struct syncst { struct rl *r; uint32_t n, cap; uint32_t *cut; uint32_t ncut, capcut; };

static int
sync_ros (struct mline *m, void *c)
{
  struct syncst *s = c;
  if (!ros_memory (m) || s->n >= s->cap)
    return 0;
  s->r[s->n].lo = m->lo;
  s->r[s->n].hi = m->hi;
  s->r[s->n].off = m->off;
  s->r[s->n].ino = m->ino;
  s->r[s->n].prot = (uint32_t) m->prot;
  s->n++;
  return 0;
}

static void
cut (struct syncst *s, uint32_t a, uint32_t b)
{
  if (a >= b)
    return;
  if (s->ncut && s->cut[2 * s->ncut - 1] == a)
    s->cut[2 * s->ncut - 1] = b;
  else if (s->ncut < s->capcut)
    {
      s->cut[2 * s->ncut] = a;
      s->cut[2 * s->ncut + 1] = b;
      s->ncut++;
    }
}

static int
sync_own (struct mline *m, void *c)
{
  struct syncst *s = c;
  if (!m->shared || !m->memfd || m->slot || m->mwc || m->gen)
    return 0;
  /* the first RISC OS line ending above m->lo (lines are sorted) */
  uint32_t lo = 0, hi = s->n;
  while (lo < hi)
    {
      uint32_t mid = (lo + hi) / 2;
      if (s->r[mid].hi <= m->lo) lo = mid + 1; else hi = mid;
    }
  uint32_t at = m->lo;
  for (uint32_t i = lo; i < s->n && s->r[i].lo < m->hi; i++)
    {
      struct rl *r = &s->r[i];
      uint32_t x = r->lo > at ? r->lo : at, y = r->hi < m->hi ? r->hi : m->hi;
      cut (s, at, x);			/* a gap: not RISC OS's file here */
      if (r->ino != m->ino || r->off + (x - r->lo) != m->off + (x - m->lo)
	  || r->prot != (uint32_t) m->prot)
	cut (s, x, y);			/* another file, or another page of it */
      at = y;
    }
  cut (s, at, m->hi);
  return 0;
}

static void sync_all_ (void);
static void
sync_all (void)
{
  struct mhelper *h = my_helper ();
  /* one at a time in this helper (its watcher, a forward, a command) */
  if (h)
    while (__atomic_exchange_n (&h->sync_lock, 1, __ATOMIC_ACQUIRE))
      futex_wait (&h->sync_lock, 1, 0);
  uint64_t a = read_cntvct ();
  sync_all_ ();
  if (h)
    {
      __atomic_store_n (&h->sync_lock, 0, __ATOMIC_RELEASE);
      futex_wake (&h->sync_lock, 1);
    }
  sh->sync_ticks += read_cntvct () - a;
  sh->syncs++;
}

static void
sync_all_ (void)
{
  const uint32_t cap = 16384, capcut = 4096;
  uint32_t bytes = cap * sizeof (struct rl) + capcut * 8;
  /* the scratch memory is kept (mapping and unmapping it each time
     meant TLB shootdowns across every core) */
  struct mhelper *hh = my_helper ();
  uint8_t *mem = hh ? (uint8_t *) hh->sync_buf : 0;
  if (!mem)
    {
      mem = (uint8_t *) lsys6 (0, bytes, 3, 0x22 /* PRIVATE|ANON */,
			       (unsigned) -1, 0, NR_mmap2);
      if ((uint32_t) mem >= 0xFFFFF000u)
	return;
      if (hh)
	hh->sync_buf = (uint32_t) mem;
    }
  struct syncst s = { (struct rl *) mem, 0, cap,
		      (uint32_t *) (mem + cap * sizeof (struct rl)), 0, capcut };
  if (maps_scan (sh->ros_pid, sync_ros, &s) >= 0
      && maps_scan (0, sync_own, &s) >= 0)
    for (uint32_t i = 0; i < s.ncut; i++)
      {
	lsys (NR_munmap, s.cut[2 * i], s.cut[2 * i + 1] - s.cut[2 * i], 0, 0);
	sh->da_dropped++;
	trace ("dropped lo/hi", s.cut[2 * i], s.cut[2 * i + 1]);
      }
  if (!hh)
    lsys (NR_munmap, (unsigned) mem, bytes, 0, 0);
}

/* close_range's fallback (kernels before 5.9): close each fd listed in
   /proc/self/fd from LOW up */
static void
close_all_from (int low)
{
  char buf[1024];
  for (int pass = 0; pass < 64; pass++)
    {
      int dfd = lsys (NR_open, (unsigned) "/proc/self/fd", 0x4000 | 0x80000, 0, 0);
      if (dfd < 0)
	return;
      int closed = 0;
      int n = lsys (NR_getdents64, (unsigned) dfd, (unsigned) buf, sizeof buf, 0);
      for (int o = 0; o < n;)
	{
	  unsigned reclen = (unsigned char) buf[o + 16] | ((unsigned char) buf[o + 17] << 8);
	  const char *name = buf + o + 19;
	  int num = 0, ok = *name != 0;
	  for (const char *q = name; *q; q++)
	    if (*q >= '0' && *q <= '9') num = num * 10 + (*q - '0');
	    else ok = 0;
	  if (ok && num >= low && num != dfd)
	    {
	      lsys (NR_close, (unsigned) num, 0, 0, 0);
	      closed++;
	    }
	  o += (int) reclen;
	}
      lsys (NR_close, (unsigned) dfd, 0, 0, 0);
      if (!closed)
	return;
    }
}

/* RISC OS's map generation word (ROM 5.31-35 on): word 0 of a memfd named
   "ROL map generation", which RISC OS bumps, with a shared FUTEX_WAKE, at
   every change to its mappings that a helper can't see for itself (PMP
   pages claimed, mapped, moved or unmapped; a PMP removed; an area's file
   changed). A watcher thread in each helper waits on it and brings this
   process's mappings into line at once, as native's workers share core 0's
   page tables. The file is made at RISC OS's first such change, so until
   then the watcher looks for it every 50 ms. */
static int
gen_fn (struct mline *m, void *c)
{
  if (m->gen && m->shared)
    {
      *(struct mline *) c = *m;
      return 1;
    }
  return 0;
}

/* Make [lo, hi) here what RISC OS has there now (ROM 5.31-36's map change
   ring says which range changed): read RISC OS's maps only up to hi, map
   each memory-file piece from its file, and unmap what RISC OS doesn't have
   there. No read of the helper's own maps. 0 if it couldn't (then
   resync in full). */
struct rangest { uint32_t lo, hi, n; struct mline m[32]; int over; };

static int
range_fn (struct mline *m, void *c)
{
  struct rangest *r = c;
  if (m->lo >= r->hi)
    return 1;				/* past it (lines are sorted) */
  if (m->hi <= r->lo)
    return 0;
  if (r->n >= 32)
    {
      r->over = 1;
      return 1;
    }
  r->m[r->n++] = *m;
  return 0;
}

static int
sync_range (uint32_t lo, uint32_t hi)
{
  lo &= ~0xFFFu;
  hi = (hi + 0xFFFu) & ~0xFFFu;
  if (hi <= lo)
    return 1;
  struct rangest r;
  r.lo = lo; r.hi = hi; r.n = 0; r.over = 0;
  if (maps_scan (sh->ros_pid, range_fn, &r) < 0 || r.over)
    return 0;
  uint32_t at = lo;
  for (uint32_t i = 0; i < r.n; i++)
    {
      struct mline *m = &r.m[i];
      uint32_t x = m->lo > at ? m->lo : at, y = m->hi < hi ? m->hi : hi;
      if (x > at)
	lsys (NR_munmap, at, x - at, 0, 0);	/* nothing there in RISC OS */
      if (ros_memory (m))
	{
	  struct mline piece = *m;
	  piece.off = m->off + (x - m->lo);
	  piece.lo = x;
	  piece.hi = y;
	  if (!map_line (&piece))
	    return 0;
	}
      else if (!m->slot && !m->mwc && !m->gen)
	lsys (NR_munmap, x, y - x, 0, 0);	/* private or reserved there */
      at = y;
    }
  if (at < hi)
    lsys (NR_munmap, at, hi - at, 0, 0);
  return 1;
}

/* Bring this helper up to generation G using the ring (ROM 5.31-36): 1 if
   done by ranges, 0 if a full resync is needed. */
static int
sync_by_ring (volatile uint32_t *page, uint32_t from, uint32_t to)
{
  uint32_t n = page[1], size = page[2], off0 = page[3];
  if (n == 0 || (n & (n - 1)) || size < 16 || to - from > n)
    {
      trace ("ring: n/size", n, size);
      return 0;
    }				/* (n a power of two: no division) */
  for (uint32_t g = from + 1; g != to + 1; g++)
    {
      volatile uint32_t *e = (volatile uint32_t *) ((uint8_t *) page + off0 + (g & (n - 1)) * size);
      uint32_t g1 = e[0];
      dmb_ish ();
      uint32_t lo = e[1], hi = e[2];
      dmb_ish ();
      if (g1 != g || e[0] != g)
	{
	  trace ("ring: entry g/want", g1, g);
	  return 0;			/* overwritten: in full */
	}
      if (hi > lo)
	{
	  uint64_t a = read_cntvct ();
	  int ok = sync_range (lo, hi);
	  sh->sync_ticks += read_cntvct () - a;
	  sh->range_syncs++;
	  if (!ok)
	    {
	      trace ("ring: range failed lo/hi", lo, hi);
	      return 0;
	    }
	}
    }
  return 1;
}

static void
watcher (void)
{
  volatile uint32_t *gen = 0;
  uint32_t seen = 0;
  const uint32_t ts50[2] = { 0, 50000000 };
  for (;;)
    {
      if (!gen)
	{
	  struct mline m = { 0 };
	  if (maps_scan (sh->ros_pid, gen_fn, &m) == 1)
	    {
	      int fd = open_ros_file (m.ino);
	      if (fd >= 0)
		{
		  int a = lsys6 (0, 4096, 1 /* READ */, 0x01 /* SHARED */,
				 (unsigned) fd, m.off >> 12, NR_mmap2);
		  lsys (NR_close, (unsigned) fd, 0, 0, 0);
		  if ((uint32_t) a < 0xFFFFF000u)
		    {
		      gen = (volatile uint32_t *) a;
		      trace ("map generation word at/value", (uint32_t) a, *gen);
		      seen = *gen;
		      sync_all ();	/* changes before we had it */
		      if (my_helper ())
			{
			  my_helper ()->gen_done = seen;
			  my_helper ()->gen_ptr = (uint32_t) a;
			}
		      continue;
		    }
		}
	    }
	  uint32_t dummy = 0;
	  futex_wait (&dummy, 0, ts50);
	  continue;
	}
      futex_wait (gen, seen, 0);
      uint32_t now = *gen;
      if (now != seen)
	{
	  uint32_t from = seen;
	  seen = now;
	  sh->gen_syncs++;
	  if (!sync_by_ring (gen, from, now))
	    sync_all ();
	  struct mhelper *mh = my_helper ();
	  if (mh)
	    {
	      mh->gen_done = seen;
	      futex_wake (&mh->gen_done, 0x7FFFFFFF);
	    }
	}
    }
}

static void
start_watcher (void)
{
  uint8_t *stk = (uint8_t *) lsys6 (0, 32768, 3, 0x22, (unsigned) -1, 0, NR_mmap2);
  if ((uint32_t) stk >= 0xFFFFF000u)
    return;
  int tid = mwcl_clone_fn (0x00000100 | 0x00000200 | 0x00000400 | 0x00000800
			   | 0x00010000 | 0x00040000,
			   stk + 32768, watcher);
  trace ("watcher tid", (uint32_t) tid, 0);
}

/* --- thread start and end -------------------------------------------------- */

void thread_begin (struct mthread *t) __attribute__ ((noreturn));
void thread_return (uint32_t r0) __attribute__ ((noreturn));

void
thread_begin (struct mthread *t)
{
  if (!t->inuse || t->state != TS_QUEUED)
    {					/* (1.18) given up on while it was made */
      mwcl_new_thread = 0;
      futex_wake ((volatile uint32_t *) &mwcl_new_thread, 1);
      thread_exit_now ();
    }
  t->tid = lsys (NR_gettid, 0, 0, 0, 0);
  if (t->tid > 0)
    sh->tidx[t->tid & 32767] = (uint16_t) (t - sh->threads + 1);
  if (t->prio != 0)			/* (1.17) set before it had a tid */
    set_prio (t, t->prio);
  set_tpidrurw (t->tp);
  t->state = TS_RUNNING;
  dmb_ish ();
  mwcl_new_thread = 0;			/* the creator may go on */
  futex_wake ((volatile uint32_t *) &mwcl_new_thread, 1);
  trace ("thread starts tid/sp", (uint32_t) t->tid, t->sp);
  mwcl_enter (t->entry, t->arg);
}

void
thread_return (uint32_t r0)
{
  struct mthread *t = self ();
  if (t)
    {
      t->result = r0;
      sh->finished++;
      ended (t, TS_FINISHED);
    }
  thread_exit_now ();
}

/* --- SWIs from aux threads ------------------------------------------------- */

static void
set_error (uint32_t *r, const void *err)
{
  r[0] = (uint32_t) err;
  r[16] |= V_BIT;
}

/* forward to core 0 and wait for the answer */
/* As native: when an aux thread forwards a SWI or faults, the task's
   forward word (MWC_SetForwardWord, Wimp_Poll's poll word) is set before
   core 0 is told. It's in the RMA, which this process shares with RISC OS
   on ROM 5.31-34 on; otherwise core 0 sets it as it serves. */
static void
set_forward_word (struct mhelper *h)
{
  uint32_t w = h->fwdword;
  if (!w)
    return;
  if (h->fwd_ok == 0)
    h->fwd_ok = need (w, w + 4) == 3 || need (w, w + 4) == 1 ? 1 : 2;
  if (h->fwd_ok == 1)
    {
      *(volatile uint32_t *) w = 1;
      dmb_ish ();
    }
}

static void
forward (struct mthread *t, uint32_t swi, uint32_t *r)
{
  set_forward_word (&sh->helpers[t->helper]);
  for (int i = 0; i < 10; i++)
    t->fwd_r[i] = r[i];
  t->fwd_swi = swi;
  t->fwd_v = 0;
  t->fwd_fl = r[16];
  t->state = TS_FWDWAIT;
  uint64_t t0 = read_cntvct ();
  t->fwd_t0_lo = (uint32_t) t0;
  t->fwd_t0_hi = (uint32_t) (t0 >> 32);
  dmb_ish ();
  t->fwd = 1;
  dmb_ish ();
  mwcl_pending = 1;
  sh->fwd_sent++;
  dmb_ish ();
  futex_wake (&mwcl_pending, 1);		/* core 0 in MWC_Core0Wait */
  lsys (NR_kill, (unsigned) sh->ros_pid, SIGUSR2, 0, 0);
  while (t->fwd == 1)
    futex_wait (&t->fwd, 1, 0);
  dmb_ish ();
  sh->fwd_total += read_cntvct () - t0;
  sh->fwd_timed++;
  for (int i = 0; i < 10; i++)
    r[i] = t->fwd_r[i];
  if (t->fwd_v)
    r[16] |= V_BIT;
  r[16] = (r[16] & 0x1FFFFFFFu) | (t->fwd_fl & 0xE0000000u);	/* (1.18) N Z C */
  t->fwd = 0;
  if (t->state == TS_FWDWAIT || t->state == TS_FWDSERVE)
    t->state = TS_RUNNING;
  uint32_t base = swi & ~(X_BIT | 0xFF000000u);
  if (base == 0x66 || base == 0x2A)	/* OS_DynamicArea, OS_ChangeDynamicArea */
    {
      /* RISC OS has bumped its map generation word for any change this
	 call made: wait for this helper's watcher to have synced to it
	 (one sync, not a second one here); without the word, sync here */
      struct mhelper *h = &sh->helpers[t->helper];
      volatile uint32_t *gen = (volatile uint32_t *) h->gen_ptr;
      if (gen)
	{
	  uint32_t want = *gen;
	  const uint32_t ts[2] = { 0, 20000000 };
	  for (int i = 0; i < 100 && (int32_t) (h->gen_done - want) < 0; i++)
	    futex_wait (&h->gen_done, h->gen_done, ts);
	}
      else
	sync_all ();
    }
}

static void
futex_wait_swi (struct mthread *t, uint32_t *r)
{
  volatile uint32_t *w = (volatile uint32_t *) r[0];
  uint64_t dl = ((uint64_t) r[3] << 32) | r[2];
  uint32_t ts[2], *tsp = 0;
  if (dl)
    {
      uint64_t now = read_cntvct ();
      if (now >= dl)
	{
	  r[0] = 4;
	  return;
	}
      ticks_to_ts (dl - now, ts);
      tsp = ts;
    }
  if (t)
    t->state = TS_FUTEX;
  sh->futex_sleeps++;
  int e = futex_wait (w, r[1], tsp);
  if (e == -EFAULT && (need ((uint32_t) w, (uint32_t) w + 4) & 1))	/* (1.24: or 3) */
    e = futex_wait (w, r[1], tsp);
  if (t && t->state == TS_FUTEX)
    t->state = TS_RUNNING;
  if (e == 0 || e == -EINTR)
    r[0] = 0;
  else if (e == -EAGAIN)
    r[0] = 1;
  else if (e == -ETIMEDOUT)
    {
      sh->futex_timeouts++;
      r[0] = 4;
    }
  else
    r[0] = 3;
}

/* r: r0-r15 and the CPSR (r[16]) of the calling thread, from its frame */
/* (level 14) Copy N bytes between the thread's memory and ours without
   faulting: 0 done, else not (an address nothing is at, even after the
   memory is mapped here as in RISC OS).  */
static int
copy_thread_mem (void *to, const void *from, unsigned n, int to_thread)
{
  struct { const void *base; unsigned len; } here = { to_thread ? from : to, n },
    there = { to_thread ? to : from, n };
  int pid = lsys (NR_getpid, 0, 0, 0, 0);
  for (int pass = 0; pass < 2; pass++)
    {
      int got = lsys6 ((unsigned) pid, (unsigned) &here, 1, (unsigned) &there, 1, 0,
		       to_thread ? NR_process_vm_writev : NR_process_vm_readv);
      if (got == (int) n)
	return 0;
      uint32_t a = (uint32_t) there.base & ~0xFFFu;
      if (pass || !(need (a, ((uint32_t) there.base + n + 0xFFF) & ~0xFFFu) & 1))
	break;
    }
  return -1;
}

/* (1.21, from UnixLib) This thread ends at a fault: its state first, then its
   task's fault word and forward word. Core 0, told of a fault, could look
   before the state said so. Never returns. */
static void __attribute__ ((noreturn))
end_faulted (struct mthread *t)
{
  struct mhelper *h = &sh->helpers[t->helper];
  uint32_t w, n = 0, fw = h->faultword & ~3u;
  set_forward_word (h);			/* (finds out whether we can write it) */
  t->end_data[0] = (uint32_t) t;
  t->end_data[1] = 1;
  if (fw && copy_thread_mem (&w, (const void *) fw, 4, 0) == 0)	/* (maps it) */
    {
      t->end_iov[0] = (uint32_t) &t->end_data[0];
      t->end_iov[4] = fw;
      t->end_iov[1] = t->end_iov[5] = 4;
      n = 1;
    }
  if (h->fwd_ok == 1 && h->fwdword)
    {
      t->end_iov[2 * n] = (uint32_t) &t->end_data[1];
      t->end_iov[4 + 2 * n] = h->fwdword;
      t->end_iov[2 * n + 1] = t->end_iov[2 * n + 5] = 4;
      n++;
    }
  t->fwd = 0;
  t->ending = 1;
  dmb_ish ();
  mwcl_end_fault (&t->state, TS_FAULTED, lsys (NR_getpid, 0, 0, 0, 0),
		  t->end_iov, n, &t->ending);
}

void
helper_swi (uint32_t *r)
{
  uint32_t pc = r[15];
  struct mthread *t = self ();
  r[16] &= ~V_BIT;
  if (r[16] & 0x20)
    {					/* Thumb: a fault, as native */
      if (t)
	{
	  t->fault_kind = 6;
	  t->fpc = pc - 2;
	  sh->faulted++;
	  end_faulted (t);		/* (1.21: its task wasn't told) */
	}
      thread_exit_now ();
    }
  uint32_t swi = *(volatile uint32_t *) (pc - 4) & 0xFFFFFF;
  uint32_t base = swi & ~X_BIT;
  if (base == 0x71)			/* OS_CallASWIR12 */
    swi = r[12];
  else if (base == 0x6F)		/* OS_CallASWI */
    swi = r[10];
  base = swi & ~X_BIT & 0xFFFFFF;

  if (base >= MWC_CHUNK && base < MWC_CHUNK + 64)
    {
      switch (base - MWC_CHUNK)
	{
	case 0:				/* Info */
	  r[0] = MWC_VERSION;
	  r[1] = sh->workers;
	  r[2] = sh->freq;
	  r[3] = sh->anchor_lo;
	  r[4] = sh->anchor_hi;
	  r[5] = sh->anchor_cs;
	  r[6] = 1;			/* the thread pointer: TPIDRURW */
	  r[7] = MWC_CHUNK;
	  r[8] = MWC_LEVEL;
	  r[9] = (uint32_t) &sh->serving;
	  return;
	case 2:				/* ThreadExit */
	  if (t)
	    {
	      t->result = r[0];
	      sh->finished++;
	      ended (t, TS_FINISHED);
	    }
	  thread_exit_now ();
	case 3:				/* FutexWait */
	  futex_wait_swi (t, r);
	  return;
	case 4:				/* FutexWake */
	  {
	    int n = futex_wake ((volatile uint32_t *) r[0], (int) r[1]);
	    if (n == -EFAULT && (need (r[0], r[0] + 4) & 1))	/* (1.24: or 3,
						   another thread has just mapped it) */
	      n = futex_wake ((volatile uint32_t *) r[0], (int) r[1]);
	    sh->futex_wakes++;
	    r[0] = n < 0 ? 0 : (uint32_t) n;
	    return;
	  }
	case 5:				/* Yield */
	  lsys (NR_sched_yield, 0, 0, 0, 0);
	  return;
	case 6:				/* ThreadInfo */
	  {
	    struct mthread *h = (struct mthread *) r[0];
	    if (h < &sh->threads[0] || h >= &sh->threads[MAXTHREADS] || !h->inuse)
	      {
		set_error (r, ERR (e_nothread));
		return;
	      }
	    r[0] = h->state;
	    r[1] = h->result;
	    r[2] = h->fault_kind;
	    r[3] = h->fsr;
	    r[4] = h->far;
	    r[5] = h->fpc;
	    r[6] = h->slices;
	    r[7] = 0;
	    r[8] = (uint32_t) &h->state;
	    return;
	  }
	case 14:			/* ReadCounter */
	  {
	    uint64_t c = read_cntvct ();
	    r[0] = (uint32_t) c;
	    r[1] = (uint32_t) (c >> 32);
	    r[2] = sh->freq;		/* (level 15) its rate */
	    return;
	  }
	case 20:			/* CacheOp: coherent; nothing to do */
	  return;
	case 21:			/* Core0Wait: never from an aux thread */
	  set_error (r, ERR (e_auxonly));
	  return;
	case 27:			/* ResumeContext (level 14) */
	  {
	    /* r0 = a fault block (MWC_SetFaultEntry): the thread goes on with
	       its r0-r15, flags and GE (and Thumb if the CPSR's T bit is set),
	       FPSCR and D0-D31.  (Not the IT bits: hswi_entry's return can't
	       set them.)  */
	    uint32_t blk[FB_SIZE / 4];
	    if (!t || (r[0] & 3)
		|| copy_thread_mem (blk, (const void *) r[0], FB_SIZE, 0) != 0)
	      {
		set_error (r, ERR (e_rctx));
		return;
	      }
	    for (unsigned i = 0; i < 16; i++)
	      r[i] = blk[4 + i];
	    uint32_t cpsr = blk[20];
	    r[16] = cpsr & 0xF80F0000u;		/* N Z C V Q, GE */
	    r[15] = (cpsr & 0x20) ? (r[15] | 1) : (r[15] & ~3u);
	    load_vfp (&blk[22], blk[21]);
	    return;
	  }
	case 28:			/* (1.17) SetPriority on itself: here,
					   with no trip to core 0 */
	  if (t && (r[0] == 0 || r[0] == (uint32_t) t))
	    {
	      int32_t old = t->prio, p = (int32_t) r[1];
	      if (r[1] != 0x80000000u)
		{
		  if (p < -16 || p > 15)
		    {
		      set_error (r, ERR (e_badprio));
		      return;
		    }
		  set_prio (t, p);
		}
	      r[0] = (uint32_t) old;
	      return;
	    }
	  break;			/* another thread's: on core 0 */
	case 25:			/* CurrentCore */
	  {
	    unsigned cpu = 0, core = 1;
	    lsys (345, (unsigned) &cpu, 0, 0, 0);	/* getcpu */
	    /* worker core n = the nth worker CPU, so 1 to MWC_Info's r1 */
	    for (unsigned c = 0; c < cpu && c < 128; c++)
	      if (sh->wmask[c / 32] & (1u << (c % 32)))
		core++;
	    r[0] = core;
	    r[1] = (uint32_t) t;
	    return;
	  }
	default:			/* the rest: on core 0 */
	  break;
	}
    }
  else if (base == 0x400C7 || base == 0x400E1)	/* (0.47) Wimp_Poll(Idle): */
    {				/* served in a callback it would switch tasks
				   there and stall the program: refused */
      set_error (r, ERR (e_wimppoll));
      return;
    }
  else if (base == 0x11 || base == 0x50 || base == 0x7C)
    {				/* (1.18) OS_Exit, OS_ExitAndDie, OS_LeaveOS: they
				   never come back, on core 0 and in another
				   program's turn: refused */
      set_error (r, ERR (e_noexit));
      if (!(swi & X_BIT) && t)
	{				/* the caller expects no return: it ends */
	  t->result = 0;
	  sh->finished++;
	  ended (t, TS_FINISHED);
	}
      return;
    }
  else if (base == 0x01 && t && swi == (*(volatile uint32_t *) (pc - 4) & 0xFFFFFF))
    {				/* (1.18) OS_WriteS: its string follows the SWI,
				   which core 0 would look for after its own:
				   as OS_Write0, then on after the string */
      uint32_t r0 = r[0];
      const char *e = (const char *) pc;
      r[0] = pc;
      forward (t, 0x02 | X_BIT, r);
      while (*e++)
	;
      r[15] = ((uint32_t) e + 3) & ~3u;
      if (!(r[16] & V_BIT))
	r[0] = r0;
      return;
    }
  else if (base == 0x6E)		/* OS_SynchroniseCodeAreas */
    {
      /* (1.24) Linux stops at the first page that isn't mapped here, with
	 -EFAULT, and leaves the rest. So the whole form (r0 bit 0 clear) did
	 the slot only, no dynamic area. That form goes to core 0, as native's
	 does (RISC OS does each area it has); so does a range with part of it
	 not mapped here, an area made since the fork, say. */
      if ((r[0] & 1) && lsys (NR_cacheflush, r[1], r[2] + 1, 0, 0) != -EFAULT)
	return;
    }
  else if (base == 0x59EC0)		/* IXSupport_LinuxSyscall: r7 number */
    {
      /* Calls that don't depend on which process makes them (no fds, no
	 mappings, no pids, no signals), with their memory in RISC OS's
	 shared memory, give the same answer here as in RISC OS's process:
	 make them here, not on core 0. The rest go to core 0. */
      switch (r[7])
	{
	case 78:			/* gettimeofday */
	case 158:			/* sched_yield */
	case 162:			/* nanosleep */
	case 263: case 403:		/* clock_gettime(64) */
	case 264: case 406:		/* clock_getres(64) */
	case 265: case 407:		/* clock_nanosleep(64) */
	case 384:			/* getrandom */
	  r[0] = (uint32_t) lsys6 (r[0], r[1], r[2], r[3], r[4], r[5], (int) r[7]);
	  sh->lsys_local++;
	  return;
	case 0xF0002:			/* ARM cacheflush (start, end): by address,
					   and the helper maps the same memory at
					   the same addresses (Strada's JIT on ROL
					   uses it for OS_SynchroniseCodeAreas) */
	  {
	    int e = lsys (NR_cacheflush, r[0], r[1], r[2], 0);
	    if (e != -EFAULT)
	      {
		r[0] = (uint32_t) e;
		sh->lsys_local++;
		return;
	      }
	    sh->lsys_fwd++;		/* (1.24) part isn't mapped here: core 0 */
	    break;
	  }
	default:
	  sh->lsys_fwd++;
	  if (r[7] < 512)
	    sh->lsys_fwd_nr[r[7]]++;
	  else
	    {
	      sh->lsys_odd++;		/* not a Linux call number: what is it? */
	      sh->lsys_odd_r7 = r[7];
	      sh->lsys_odd_swi = swi;
	    }
	  trace ("forward linux call nr/r0", r[7], r[0]);
	  break;
	}
    }

  if (!t)
    {					/* not one of ours: shouldn't happen */
      set_error (r, ERR (e_thumb));
      return;
    }
  trace ("forward swi/pc", swi, pc);
  forward (t, swi | X_BIT, r);
}

/* --- signals: faults, kill, suspend ---------------------------------------- */

/* The fault status as native MWC gives it (MWC_ThreadInfo r3): a
   short-descriptor FSR, as RISC OS's own MMU reports it.  The kernel puts
   its record of the fault in the sigcontext's error_code: an FSR from a
   32-bit kernel, an ESR from a 64-bit one (EC 0x20/0x24: instruction or
   data abort from a lower level), which is turned into the FSR the same
   fault gives on native.  */
static uint32_t
fault_fsr (uint32_t ec, int sig, int code)
{
  uint32_t cls = ec >> 26;
  if (sig != SIGSEGV && sig != SIGBUS)
    return 0;
  if ((ec & ~(1u << 11)) == 0)
    /* Only the write bit (RISC OS on Linux, 9 Dec: &0 for a read, &800
       for a write): the kind of fault from the signal's code instead,
       as a page fault (SEGV_MAPERR 1: translation, SEGV_ACCERR 2:
       permission; SIGBUS: alignment).  */
    return ec | (sig == SIGBUS ? 0x1 : code == 2 ? 0xF : 0x7);
  if (cls != 0x20 && cls != 0x24)
    return ec;					/* an FSR already */
  uint32_t dfsc = ec & 0x3F, lvl = dfsc & 3, fsr;
  switch (dfsc >> 2)
    {
    case 1: fsr = lvl <= 1 ? 0x5 : 0x7; break;		/* translation */
    case 2: fsr = lvl <= 1 ? 0x3 : 0x6; break;		/* access flag */
    case 3: fsr = lvl <= 1 ? 0xD : 0xF; break;		/* permission */
    default: fsr = dfsc == 0x21 ? 0x1 : 0x8; break;	/* alignment; other */
    }
  if (cls == 0x24 && (ec & (1u << 6)))
    fsr |= 1u << 11;					/* WnR: a write */
  return fsr;
}

struct siginfo_arm { int signo, errno_, code; uint32_t addr; };

/* (1.27) May this thread try the access again? Not without end: a 32-bit
   ARM Linux says MAPERR for some faults at memory that is mapped (a
   misaligned LDM or STM it does itself). 64 times running at the same place,
   each within a second of the last, is a real fault. */
static int
try_again (uint32_t addr, uint32_t pc)
{
  struct mthread *t = self ();
  uint64_t now = read_cntvct ();
  if (!t)
    return 1;
  if (t->again_n && t->again_addr == addr && t->again_pc == pc
      && now - t->again_t0 < sh->freq)
    {
      t->again_t0 = now;
      return ++t->again_n <= 64;
    }
  t->again_addr = addr;
  t->again_pc = pc;
  t->again_t0 = now;
  t->again_n = 1;
  return 1;
}

void
helper_signal (int sig, struct siginfo_arm *info, uint8_t *uc)
{
  uint32_t *r = (uint32_t *) (uc + 32);	/* r0-r15, CPSR */
  trace ("signal sig/addr", (uint32_t) sig, info->addr);
  if (sig == SIGSEGV && (info->code == 1 || info->code == 2) /* MAPERR, ACCERR */
      && info->addr < 0xFFFF0000u)	/* (level 14: not a null check's &FFFFFFFC) */
    {
      int k = need (info->addr & ~0xFFFu, (info->addr & ~0xFFFu) + 4096);
      if (k == 1 || (k == 3 && (info->code == 1 || mapped_now (info->addr))
		     && try_again (info->addr, r[15])))
	return;				/* RISC OS's memory, mapped here now (1.24:
					   or by another thread just before): again.
					   (1.27, from David Sharp) Nothing was
					   mapped there at the fault and it is now, so
					   the fault is out of date whatever the
					   access; if that isn't allowed, the next try
					   says so (ACCERR) */
    }
  struct mthread *t = self ();
  if (!t)
    {
      if (sig == SIGSEGV || sig == SIGBUS || sig == SIGILL)
	{
	  trace ("fault, unknown thread, addr/pc", info->addr, r[15]);
	  thread_exit_now ();
	}
      if (sig == SIGUSR1)
	thread_exit_now ();		/* (1.18) killed, and freed before the
					   signal came (a parked helper) */
      return;
    }
  switch (sig)
    {
    case SIGUSR1:			/* MWC_Kill */
      sh->killed++;
      ended (t, TS_KILLED);
      thread_exit_now ();
    case SIGUSR2:			/* MWC_ThreadSuspend */
      {
	for (int i = 0; i < 16; i++)
	  t->ctx[i] = r[i];
	t->ctx[16] = r[16];
	save_vfp (t->d, &t->ctx[17]);
	uint32_t old = t->state, n;
	t->state = TS_SUSPENDED;
	dmb_ish ();
	/* (1.18) resumed and suspended again before this thread got to run,
	   it's still stopped here (the new signal waits): say so again, or
	   the one who asked would wait for ever */
	for (;;)
	  {
	    /* t->resume counts the resumes: one between the looks below and
	       the sleep changes it, whatever the count is by then */
	    uint32_t g = t->resume;
	    dmb_ish ();
	    n = t->susp_count;
	    if (n == 0)
	      break;
	    dmb_ish ();
	    if (t->susp_state != 2)
	      {
		t->susp_state = 2;
		futex_wake (&t->susp_state, 0x7FFFFFFF);
	      }
	    futex_wait (&t->resume, g, 0);
	  }
	t->susp_state = 0;
	if (t->state == TS_SUSPENDED)
	  t->state = old;
	return;				/* rt_sigreturn: on where it was */
      }
    default:				/* a fault */
      trace ("fault addr/pc", info->addr, r[15]);
      t->fault_kind = sig == SIGILL ? 1 : (info->addr == r[15] ? 3 : 4);
      t->far = info->addr;
      t->fpc = r[15];
      t->fsr = fault_fsr (*(uint32_t *) (uc + 24), sig, info->code);	/* error_code */
      uint32_t fe = sh->helpers[t->helper].fentry;
      extern char module_start[], __module_end[];
      if (fe && !t->in_fault
	  && (r[15] < (uint32_t) module_start || r[15] >= (uint32_t) __module_end))
	{
	  /* (level 14) the thread handles it: its fault block below its sp,
	     then on at the routine (r0 = the block, r1 = its handle, sp =
	     the block, lr = 0), as native.  A fault while writing the block
	     ends the thread as before.  */
	  uint32_t sp = (r[13] - FB_SIZE) & ~7u;
	  uint32_t b[FB_SIZE / 4];
	  t->in_fault = 1;
	    {
	      b[0] = t->fault_kind;
	      b[1] = t->fsr;
	      b[2] = t->far;
	      b[3] = t->fpc;
	      for (unsigned i = 0; i < 16; i++)
		b[4 + i] = r[i];
	      b[20] = r[16];
	      /* VFP from the signal frame (uc_regspace: magic &56465001,
		 size, D0-D31, FPSCR), else the registers as they are */
	      const uint32_t *vf = (const uint32_t *) (uc + 232);
	      if (vf[0] == 0x56465001u)
		{
		  for (unsigned i = 0; i < 64; i++)
		    b[22 + i] = vf[2 + i];
		  b[21] = vf[66];
		}
	      else
		save_vfp (&b[22], &b[21]);
	      if (copy_thread_mem ((void *) sp, b, FB_SIZE, 1) != 0)
		goto no_block;
	      r[0] = sp;
	      r[1] = (uint32_t) t;
	      r[13] = sp;
	      r[14] = 0;
	      r[15] = fe & ~1u;
	      r[16] = (r[16] & 0xF80F0000u) | 0x10 | ((fe & 1) ? 0x20 : 0);
	      t->in_fault = 0;
	      sh->fdeliv++;
	      return;			/* rt_sigreturn: on at the routine */
	    }
	no_block:
	  t->in_fault = 0;
	}
      sh->faulted++;
      /* (0.47, native b86) every register, as at the fault */
      sh->lf_handle = (uint32_t) t;
      sh->lf_kind = t->fault_kind;
      sh->lf_fsr = t->fsr;
      sh->lf_far = t->far;
      sh->lf_pc = t->fpc;
      for (unsigned i = 0; i < 17; i++)
	sh->lf_regs[i] = r[i];
      sh->lf_time = read_cntvct ();
      end_faulted (t);
    }
}

/* --- the helper's own (main) thread ----------------------------------------- */

struct ksigaction { uint32_t handler, flags, restorer; uint32_t mask[2]; };
#define SA_SIGINFO	4u
#define SA_NODEFER	0x40000000u
#define SA_RESTART	0x10000000u
#define SA_RESTORER	0x04000000u

static void
handle (int sig, unsigned flags)
{
  struct ksigaction a = { (uint32_t) hsig_entry, SA_SIGINFO | SA_RESTORER | flags,
			  (uint32_t) hsig_restorer, { 0, 0 } };
  lsys (NR_rt_sigaction, (unsigned) sig, (unsigned) &a, 0, 8);
}

void
helper_main (void *arg)
{
  struct mhelper *me = (struct mhelper *) arg;	/* (not a static: the RMA is shared) */

  /* The fork gave this process a copy of every fd RISC OS's process has:
     every task's sockets (the Internet module's) and open files are among
     them. Holding them would keep a socket's other end from ever seeing
     EOF, so a task waiting for its peer to close never ends (Strada's
     WebKit processes, 9 Dec). The helper needs none of them: its mappings
     (the shared block, the slot, the areas) keep their files alive, and it
     opens what it needs through /proc. Keep 0-2 (the console, for trace). */
  int cr = lsys (NR_close_range, 3, 0xFFFFFFFFu, 0, 0);
  if (cr != 0)
    close_all_from (3);
  if (sh->trace)
    {					/* how many are left (0-2, and /proc's own) */
      char buf[512];
      int n = 0, dfd = lsys (NR_open, (unsigned) "/proc/self/fd", 0x4000 | 0x80000, 0, 0);
      int got = dfd >= 0 ? lsys (NR_getdents64, (unsigned) dfd, (unsigned) buf, sizeof buf, 0) : 0;
      for (int o = 0; o < got; o += (unsigned char) buf[o + 16] | ((unsigned char) buf[o + 17] << 8))
	if (buf[o + 19] != '.')
	  n++;
      if (dfd >= 0)
	lsys (NR_close, (unsigned) dfd, 0, 0, 0);
      trace ("fds closed: close_range/fds left", (uint32_t) cr, (uint32_t) n);
    }

  /* SWIs from this process's threads come to us, not to RISC OS's handler
     (fork kept RISC OS's registration); FPA instructions stay undefined */
  lsys (NR_prctl, PR_RISCOS_UND, 0, 0, 0);
  if (lsys (NR_prctl, PR_RISCOS_SWI, (unsigned) hswi_entry, 0x2080003C, 0) != 0)
    {
      /* no fast entry in this kernel: SWIs come as SIGSYS from seccomp */
      struct ksigaction a = { (uint32_t) hswi_entry, SA_SIGINFO | SA_NODEFER | SA_RESTORER,
			      (uint32_t) hsig_restorer, { 0, 0 } };
      lsys (NR_rt_sigaction, SIGSYS, (unsigned) &a, 0, 8);
    }
  /* run on the worker CPUs only, as native's threads run on cores 1-3 */
  if (sh->workers > 1 || sh->wmask[0] | sh->wmask[1] | sh->wmask[2] | sh->wmask[3])
    lsys (NR_sched_setaffinity, 0, sizeof sh->wmask, (unsigned) sh->wmask, 0);
  handle (SIGSEGV, SA_NODEFER);
  handle (SIGBUS, SA_NODEFER);
  handle (SIGILL, SA_NODEFER);
  handle (SIGUSR1, 0);
  handle (SIGUSR2, SA_RESTART);
  /* RISC OS's other signals (its timers, I/O) mean nothing here */
  uint32_t block[2] = { 0, 0 };
  for (int s = 1; s <= 64; s++)
    if (s != SIGSEGV && s != SIGBUS && s != SIGILL && s != SIGUSR1 && s != SIGUSR2
	&& s != SIGKILL && s != SIGSTOP && s != SIGCONT && s != SIGSYS)
      block[(s - 1) / 32] |= 1u << ((s - 1) % 32);
  lsys (NR_rt_sigprocmask, 0 /* SIG_BLOCK */, (unsigned) block, 0, 8);

  start_watcher ();
  /* (read the command count before saying ready: core 0 may send the
     first command the moment it sees ready, and it mustn't be taken as
     already seen; that lost a first MWC_ThreadCreate now and then) */
  uint32_t seen = me->cmd;
  dmb_ish ();
  me->ready = 1;
  futex_wake (&me->ready, 1);
  for (;;)
    {
      while (me->cmd == seen)
	futex_wait (&me->cmd, seen, 0);
      seen = me->cmd;
      dmb_ish ();
      int res = 0;
      uint32_t type = me->cmd_type;	/* (1.18) once: core 0 may take it back */
      if (type == CMD_CREATE)
	{
	  struct mthread *t = (struct mthread *) me->cmd_arg;
	  if (!t->inuse || t->state != TS_QUEUED || t->tid)
	    {				/* (1.18) given up on meanwhile */
	      res = -EAGAIN;
	      goto done;
	    }
	  if (!need (t->sp - 64, t->sp) || (t->tp && !need (t->tp, t->tp + 4)))	/* 0: not shareable */
	    {
	      trace ("not shared sp/tp", t->sp, t->tp);
	      res = -EFAULT;
	      goto done;
	    }
	  mwcl_new_thread = t;
	  /* CLONE_VM|FS|FILES|SIGHAND|THREAD|SYSVSEM (TPIDRURO stays the
	     HAL's: the thread pointer is TPIDRURW, set as it starts) */
	  int tid = mwcl_clone (0x00000100 | 0x00000200 | 0x00000400 | 0x00000800
				| 0x00010000 | 0x00040000,
				(void *) t->sp, (void *) t->tp);
	  trace ("clone tid", (uint32_t) tid, 0);
	  if (tid < 0)
	    {
	      mwcl_new_thread = 0;
	      res = tid;
	    }
	  else
	    while (mwcl_new_thread)
	      futex_wait ((volatile uint32_t *) &mwcl_new_thread, (uint32_t) t, 0);
	}
      else if (type == CMD_REVALIDATE)
	sync_all ();
      else
	res = -EAGAIN;			/* (1.18) taken back by core 0 */
    done:
      me->cmd_result = res;
      dmb_ish ();
      me->cmd_done = seen;
      futex_wake (&me->cmd_done, 1);
    }
}
