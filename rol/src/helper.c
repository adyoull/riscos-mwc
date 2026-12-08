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

ERROR_BLOCK (e_auxonly, 0x81A50B, "MWC: not from an aux thread");
ERROR_BLOCK (e_nothread, 0x81A508, "MWC: no such thread");
ERROR_BLOCK (e_thumb, 0x81A50F, "MWC: unknown SWI");

#define X_BIT 0x20000u
#define V_BIT 0x10000000u


/* --- small things --------------------------------------------------------- */

static struct mthread *
self (void)
{
  int tid = lsys (NR_gettid, 0, 0, 0, 0);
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

static void
ended (struct mthread *t, uint32_t state)
{
  t->state = state;
  dmb_ish ();
  futex_wake (&t->state, 0x7FFFFFFF);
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
  char path[40], buf[2048];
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
static int
ros_fd_of (uint32_t ino)
{
  char path[48], buf[1024];
  procpath (path, sh->ros_pid, "/fd");
  int dfd = lsys (NR_open, (unsigned) path, 0x4000 /* O_DIRECTORY */ | 0x80000, 0, 0);
  if (dfd < 0)
    {
      trace ("can't open ros fd dir, err", (uint32_t) dfd, 0);
      return -1;
    }
  int found = -1, seen = 0, last = 0;
  uint32_t lastino = 0;
  for (;;)
    {
      int n = lsys (NR_getdents64, (unsigned) dfd, (unsigned) buf, sizeof buf, 0);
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
	      if (last == 0 && st[24] == ino && st[25] == 0)	/* st_ino at 96 (EABI stat64) */
		found = num;
	    }
	  o += (int) reclen;
	}
      if (found >= 0)
	break;
    }
  lsys (NR_close, (unsigned) dfd, 0, 0, 0);
  if (found < 0)
    {
      trace ("fds seen / last stat", (uint32_t) seen, (uint32_t) last);
      trace ("last ino / wanted", lastino, ino);
    }
  return found;
}

/* Make [lo, hi) usable here. 1 = it already is, or now is (shared with
   RISC OS); 0 = it isn't RISC OS's shareable memory. */
static int
need (uint32_t lo, uint32_t hi)
{
  struct find f = { lo, hi, { 0 } };
  if (maps_scan (0, find_fn, &f) < 0)
    return 2;				/* can't tell: let it go */
  if (f.m.hi && f.m.shared)
    return 1;				/* here already, shared */
  /* not here, or here privately: a stale copy, or (often) RISC OS's
     reservation of address space for areas, inherited at the fork, which
     an area made since may now use. RISC OS's own map says which. */
  f.m.hi = 0;
  if (maps_scan (sh->ros_pid, find_fn, &f) <= 0)
    {
      trace ("not in RISC OS lo/hi", lo, hi);
      return 0;				/* nothing there in RISC OS either */
    }
  if (!f.m.shared || !f.m.memfd || f.m.slot || f.m.mwc)
    {
      sh->da_refused++;			/* RISC OS's, but private */
      trace ("private memory at lo/addr", f.m.lo, lo);
      return 0;
    }
  int n = ros_fd_of (f.m.ino);
  if (n < 0)
    {
      trace ("no fd for area at/ino", f.m.lo, f.m.ino);
      sh->da_refused++;
      return 0;
    }
  char fp[64], *e;
  procpath (fp, sh->ros_pid, "/fd/");
  e = fp;
  while (*e) e++;
  char d[12]; int k = 0;
  for (unsigned v = (unsigned) n; v; v /= 10) d[k++] = (char) ('0' + v % 10);
  while (k) *e++ = d[--k];
  *e = 0;
  int fd = lsys (NR_open, (unsigned) fp, 2 /* O_RDWR */ | 0x80000, 0, 0);
  if (fd < 0)
    {
      trace ("can't open area fd/err", (uint32_t) n, (uint32_t) fd);
      sh->da_refused++;
      return 0;
    }
  int a = lsys6 (f.m.lo, f.m.hi - f.m.lo, 7 /* RWX */, 0x11 /* SHARED|FIXED */,
		 (unsigned) fd, f.m.off >> 12, NR_mmap2);
  lsys (NR_close, (unsigned) fd, 0, 0, 0);
  if ((uint32_t) a != f.m.lo)
    {
      trace ("map area failed at/err", f.m.lo, (uint32_t) a);
      sh->da_refused++;
      return 0;
    }
  sh->da_maps++;
  struct mhelper *h = my_helper ();
  if (h)
    h->maps++;
  trace ("mapped area lo/hi", f.m.lo, f.m.hi);
  return 1;
}

/* A dynamic area went (Service_DynamicAreaRemove): drop each area mapping
   here that RISC OS no longer has at the same place, so a new area there
   maps afresh. */
struct reval { struct mline own; int same; };

static int
reval_ros (struct mline *m, void *c)
{
  struct reval *r = c;
  if (m->ino == r->own.ino && r->own.lo >= m->lo && r->own.lo < m->hi)
    {
      r->same = 1;
      return 1;
    }
  return m->lo > r->own.lo;		/* the lines are sorted */
}

static int
reval_own (struct mline *m, void *c)
{
  (void) c;
  if (!m->shared || !m->memfd || m->slot || m->mwc)
    return 0;
  struct reval r = { *m, 0 };
  if (maps_scan (sh->ros_pid, reval_ros, &r) < 0)
    return 1;
  if (!r.same)
    {
      lsys (NR_munmap, m->lo, m->hi - m->lo, 0, 0);
      sh->da_dropped++;
      trace ("dropped area lo/hi", m->lo, m->hi);
    }
  return 0;
}

static void
revalidate (void)
{
  maps_scan (0, reval_own, 0);
}

/* --- thread start and end -------------------------------------------------- */

void thread_begin (struct mthread *t) __attribute__ ((noreturn));
void thread_return (uint32_t r0) __attribute__ ((noreturn));

void
thread_begin (struct mthread *t)
{
  t->tid = lsys (NR_gettid, 0, 0, 0, 0);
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
static void
forward (struct mthread *t, uint32_t swi, uint32_t *r)
{
  for (int i = 0; i < 10; i++)
    t->fwd_r[i] = r[i];
  t->fwd_swi = swi;
  t->fwd_v = 0;
  t->state = TS_FWDWAIT;
  dmb_ish ();
  t->fwd = 1;
  mwcl_pending = 1;
  sh->fwd_sent++;
  dmb_ish ();
  lsys (NR_kill, (unsigned) sh->ros_pid, SIGUSR2, 0, 0);
  while (t->fwd == 1)
    futex_wait (&t->fwd, 1, 0);
  dmb_ish ();
  for (int i = 0; i < 10; i++)
    r[i] = t->fwd_r[i];
  if (t->fwd_v)
    r[16] |= V_BIT;
  t->fwd = 0;
  if (t->state == TS_FWDWAIT || t->state == TS_FWDSERVE)
    t->state = TS_RUNNING;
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
  if (e == -EFAULT && need ((uint32_t) w, (uint32_t) w + 4) == 1)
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
	  ended (t, TS_FAULTED);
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
	    if (n == -EFAULT && need (r[0], r[0] + 4) == 1)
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
	    return;
	  }
	case 20:			/* CacheOp: coherent; nothing to do */
	  return;
	case 21:			/* Core0Wait: never from an aux thread */
	  set_error (r, ERR (e_auxonly));
	  return;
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
  else if (base == 0x6E)		/* OS_SynchroniseCodeAreas */
    {
      if (r[0] & 1)
	lsys (NR_cacheflush, r[1], r[2] + 1, 0, 0);
      else
	lsys (NR_cacheflush, 0x8000, 0x20000000, 0, 0);
      return;
    }
  else if (base == 0x42)		/* OS_ReadMonotonicTime */
    {
      r[0] = cs_now ();
      trace ("monotonic cs/anchor", r[0], sh->anchor_cs);
      return;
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

struct siginfo_arm { int signo, errno_, code; uint32_t addr; };

void
helper_signal (int sig, struct siginfo_arm *info, uint8_t *uc)
{
  uint32_t *r = (uint32_t *) (uc + 32);	/* r0-r15, CPSR */
  if (sig == SIGSEGV && info->code == 1 /* SEGV_MAPERR */
      && need (info->addr, info->addr + 1) == 1)
    return;				/* a dynamic area made after the fork: mapped now */
  struct mthread *t = self ();
  if (!t)
    {
      if (sig == SIGSEGV || sig == SIGBUS || sig == SIGILL)
	{
	  trace ("fault, unknown thread, addr/pc", info->addr, r[15]);
	  thread_exit_now ();
	}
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
	uint32_t old = t->state;
	t->state = TS_SUSPENDED;
	dmb_ish ();
	t->susp_state = 2;
	futex_wake (&t->susp_state, 0x7FFFFFFF);
	while (t->susp_count)
	  futex_wait (&t->susp_count, t->susp_count, 0);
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
      t->fsr = (uint32_t) info->code;
      sh->faulted++;
      if (sh->helpers[t->helper].faultword)
	*(volatile uint32_t *) sh->helpers[t->helper].faultword = (uint32_t) t;
      ended (t, TS_FAULTED);
      thread_exit_now ();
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

  me->ready = 1;
  futex_wake (&me->ready, 1);

  uint32_t seen = me->cmd;
  for (;;)
    {
      while (me->cmd == seen)
	futex_wait (&me->cmd, seen, 0);
      seen = me->cmd;
      dmb_ish ();
      int res = 0;
      if (me->cmd_type == CMD_CREATE)
	{
	  struct mthread *t = (struct mthread *) me->cmd_arg;
	  if (!need (t->sp - 64, t->sp) || (t->tp && !need (t->tp, t->tp + 4)))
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
	  if (tid < 0)
	    {
	      mwcl_new_thread = 0;
	      res = tid;
	    }
	  else
	    while (mwcl_new_thread)
	      futex_wait ((volatile uint32_t *) &mwcl_new_thread, (uint32_t) t, 0);
	}
      else if (me->cmd_type == CMD_REVALIDATE)
	revalidate ();
    done:
      me->cmd_result = res;
      dmb_ish ();
      me->cmd_done = seen;
      futex_wake (&me->cmd_done, 1);
    }
}
