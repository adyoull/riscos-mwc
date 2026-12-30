/* mwcl.c: MWC for RISC OS on Linux, the module (core 0) side.
   Same SWIs, same numbers and the same version as native MWC; aux threads
   are Linux threads in a helper process per task (helper.c).
   Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
#include "mwcl.h"

ERROR_BLOCK (e_notrol, 0x824400, "MWC: this build is for RISC OS on Linux (on a Pi 4 or i.MX6, load the native MWC: !Cores does this itself)");
ERROR_BLOCK (e_nothread, 0x824408, "MWC: no such thread");
ERROR_BLOCK (e_notfinished, 0x824409, "MWC: thread hasn't finished");
ERROR_BLOCK (e_toomany, 0x82440A, "MWC: too many threads");
ERROR_BLOCK (e_auxonly, 0x82440B, "MWC: aux threads only");
ERROR_BLOCK (e_unknown, 0x82440F, "MWC: unknown SWI");
static int no_waitv;
ERROR_BLOCK (e_helper, 0x824410, "MWC: couldn't start a helper process");
ERROR_BLOCK (e_notshared, 0x824419, "MWC: the thread's stack is in memory RISC OS on Linux can't share with threads");
ERROR_BLOCK (e_inuse, 0x824412, "MWC: in use");
ERROR_BLOCK (e_mem, 0x824413, "MWC: no memory for the shared block");
ERROR_BLOCK (e_badop, 0x824414, "MWC: bad cache operation");
ERROR_BLOCK (e_ended, 0x824417, "MWC: thread has ended");
ERROR_BLOCK (e_self, 0x824418, "MWC: a thread can't suspend itself");
ERROR_BLOCK (e_notaux, 0x82440B, "MWC: this SWI is only for threads on worker cores");
ERROR_BLOCK (e_badprio, 0x824425, "MWC: a priority must be -16 to 15");

struct mshared *sh;
struct mthread *volatile mwcl_new_thread;
static void *pw;
static int ticker_on, irq_on, filt_on;

/* (0.47) core 0's time per Wimp task, from the Wimp filters (as native):
   between a task's return from Wimp_Poll and its next Wimp_Poll the time
   is that task's. Only ever touched in the RISC OS process. */
#define C0_MAX 64
static struct
{
  uint32_t cur, n, next;
  uint64_t st;
  struct { uint32_t h, polls; uint64_t t; } e[C0_MAX];
} c0;

extern uint32_t mwcl_halclear, mwcl_halclear_sb;
extern char irq524_handler[], ticker[];

#define X_BIT 0x20000u

/* --- time --------------------------------------------------------------- */

void
ticks_to_ts (uint64_t ticks, uint32_t *ts)
{
  uint64_t f = sh->freq ? sh->freq : 54000000;
  ts[0] = (uint32_t) (ticks / f);
  ts[1] = (uint32_t) ((ticks % f) * 1000000000ull / f);
}

uint32_t
cs_now (void)
{
  uint64_t a = ((uint64_t) sh->anchor_hi << 32) | sh->anchor_lo;
  uint64_t f = sh->freq ? sh->freq : 54000000;
  return sh->anchor_cs + (uint32_t) ((read_cntvct () - a) * 100 / f);
}

/* --- tracing (MWC$Trace set at load: lines on Linux's stderr) ---------------- */

static void
hex8 (char *p, uint32_t v)
{
  for (int i = 7; i >= 0; i--, v >>= 4)
    p[i] = "0123456789ABCDEF"[v & 15];
}

void
trace (const char *s, uint32_t a, uint32_t b)
{
  if (!sh || !sh->trace)
    return;
  char buf[96];
  int n = 0;
  const char *pfx = "MWC: ";
  while (*pfx)
    buf[n++] = *pfx++;
  while (*s && n < 60)
    buf[n++] = *s++;
  buf[n++] = ' ';
  hex8 (buf + n, a);
  n += 8;
  buf[n++] = ' ';
  hex8 (buf + n, b);
  n += 8;
  buf[n++] = 10;
  lsys (4 /* write */, 2, (unsigned) buf, (unsigned) n, 0);
}

/* --- small things ---------------------------------------------------------- */

static uint32_t
cur_wimp (void)
{
  regs r = {{ 5 }};
  if (swix_regs (0x400F2 /* Wimp_ReadSysInfo */, &r))
    return 0;
  return r.r[0];
}

/* The task paged in, as native MWC knows it: by its application space.
   Here that's the Wimp slot file mapped at &8000 in RISC OS's process; its
   inode is the task's id. 0 if none can be found (then the Wimp handle,
   with the top bit set, stands in). */
static int
slot_fn (struct mline *m, void *c)
{
  if (m->lo <= 0x8000 && m->hi > 0x8000)
    {
      *(uint32_t *) c = m->memfd ? m->ino : 0;
      return 1;
    }
  return m->lo > 0x8000;
}

static uint32_t
cur_task_slow (void)
{
  uint32_t ino = 0;
  maps_scan (0, slot_fn, &ino);
  return ino ? ino : (cur_wimp () | 0x80000000u);
}

/* cur_task, quickly: reading /proc/self/maps costs about 200 us (QEMU),
   and serve_callback needs it for every forwarded SWI. A Wimp handle that
   exactly one helper has (from a /proc reading) names that helper's task;
   otherwise (a program started from a task has its parent's handle until
   Wimp_Initialise; a task with no helper) read /proc and note the handle. */
static uint32_t
cur_task (void)
{
  uint32_t wimp = cur_wimp ();
  struct mhelper *only = 0;
  int n = 0;
  if (wimp)
    for (unsigned i = 0; i < MAXHELPERS; i++)
      if (sh->helpers[i].inuse && sh->helpers[i].wimp == wimp)
	{
	  only = &sh->helpers[i];
	  n++;
	}
  if (n == 1 && only->wimp_sure)
    return only->task;
  uint32_t task = cur_task_slow ();
  for (unsigned i = 0; i < MAXHELPERS; i++)
    if (sh->helpers[i].inuse && sh->helpers[i].task == task)
      {
	sh->helpers[i].wimp = wimp;
	sh->helpers[i].wimp_sure = 1;
      }
    else if (sh->helpers[i].inuse && sh->helpers[i].wimp == wimp)
      sh->helpers[i].wimp_sure = 0;	/* that handle is another's now */
  return task;
}

static struct mthread *
thread_of (uint32_t h)
{
  struct mthread *t = (struct mthread *) h;
  if (t < &sh->threads[0] || t >= &sh->threads[MAXTHREADS]
      || ((uint32_t) t - (uint32_t) &sh->threads[0]) % sizeof (struct mthread)
      || !t->inuse)
    return 0;
  return t;
}

static int
live (struct mthread *t)
{
  uint32_t s = t->state;		/* (1.18) once: it changes as we look, and
					   suspended, then running, looked ended */
  return t->inuse && !(s >= TS_FINISHED && s <= TS_FAULTED);
}

static struct mhelper *
helper_of_task (uint32_t task)
{
  for (unsigned i = 0; i < MAXHELPERS; i++)
    if (sh->helpers[i].inuse && sh->helpers[i].task == task)
      return &sh->helpers[i];
  return 0;
}

static void *helper_stack;

/* Kill a helper and reap it, without ever blocking for long: if RISC OS's
   process ignores SIGCHLD, a blocking wait4 for one child waits for all of
   them (another task's helper too), so poll with WNOHANG and stop when it's
   reaped or gone. */
static void
kill_reap (int pid)
{
  if (pid <= 0)
    return;
  lsys (NR_kill, (unsigned) pid, SIGKILL, 0, 0);
  uint32_t ts[2] = { 0, 1000000 };	/* 1 ms */
  uint32_t dummy = 0;
  for (int i = 0; i < 1000; i++)
    {
      int r = lsys (NR_wait4, (unsigned) pid, 0, 1 /* WNOHANG */, 0);
      if (r == pid || r == -10 /* ECHILD */)
	return;
      if (lsys (NR_kill, (unsigned) pid, 0, 0, 0) == -ESRCH)
	return;				/* gone (reaped by the kernel) */
      futex_wait (&dummy, 0, ts);	/* a 1 ms sleep */
    }
  trace ("helper not reaped pid", (uint32_t) pid, 0);
}

static struct mhelper *
start_helper (uint32_t task)
{
  struct mhelper *h = 0;
  for (unsigned i = 0; i < MAXHELPERS; i++)
    if (!sh->helpers[i].inuse)
      {
	h = &sh->helpers[i];
	break;
      }
  if (!h)
    return 0;
  memset (h, 0, sizeof *h);
  h->inuse = 1;
  h->task = task;
  h->wimp = cur_wimp ();
  h->wimp_sure = 0;
  /* the helper's own thread runs on this (private, copied by fork) stack */
  int pid = mwcl_fork (helper_main, (char *) helper_stack + 65536, h);
  if (pid <= 0)
    {
      h->inuse = 0;
      return 0;
    }
  h->pid = pid;
  trace ("helper forked pid", (uint32_t) pid, 0);
  uint64_t end = read_cntvct () + (uint64_t) sh->freq * 2;
  uint32_t ts[2] = { 0, 20000000 };
  while (!h->ready && read_cntvct () < end)
    futex_wait (&h->ready, 0, ts);
  trace ("helper ready", h->ready, 0);
  if (!h->ready)
    {
      kill_reap (pid);
      h->inuse = 0;
      return 0;
    }
  return h;
}

static int
helper_cmd (struct mhelper *h, uint32_t type, uint32_t arg)
{
  h->cmd_type = type;
  h->cmd_arg = arg;
  dmb_ish ();
  uint32_t n = h->cmd + 1;
  h->cmd = n;
  futex_wake (&h->cmd, 1);
  uint64_t end = read_cntvct () + (uint64_t) sh->freq * 2;
  uint32_t ts[2] = { 0, 20000000 };
  while (h->cmd_done != n)
    {
      if (read_cntvct () >= end)
	{
	  /* has the helper gone? (wait4 WNOHANG) */
	  if (lsys (NR_wait4, (unsigned) h->pid, 0, 1, 0) == h->pid
	      || lsys (NR_kill, (unsigned) h->pid, 0, 0, 0) == -ESRCH)
	    {
	      trace ("helper died pid", (uint32_t) h->pid, 0);
	      h->pid = 0;
	      return -ESRCH;
	    }
	  /* (1.18) take it back (a stopped helper would do it when it goes
	     on, with a record that's free or another's by then), unless the
	     helper is just doing it */
	  h->cmd_type = 0;
	  dmb_ish ();
	  for (int i = 0; i < 5 && h->cmd_done != n; i++)
	    futex_wait (&h->cmd_done, h->cmd_done, ts);
	  if (h->cmd_done == n)
	    break;
	  return -ETIMEDOUT;
	}
      futex_wait (&h->cmd_done, h->cmd_done, ts);
    }
  return h->cmd_result;
}

static void unchain_exit (struct mhelper *h);
static int busy;			/* serving now (core 0 only) */
static uint32_t busy_in;		/* (1.18) the task paged in as it serves */
static uint64_t busy_t;			/* (1.35) when it was last looked at */

static void serve_over (uint32_t task);
static void kill_thread (struct mthread *t);
static void
end_task (uint32_t task)
{
  struct mhelper *h = helper_of_task (task);
  serve_over (task);			/* (1.18) */
  if (!h)
    return;
  if (h->exitset && task == cur_task ())	/* (b88) as native's free_task */
    unchain_exit (h);
  kill_reap (h->pid);
  h->pid = 0;
  for (unsigned i = 0; i < MAXTHREADS; i++)
    {
      struct mthread *t = &sh->threads[i];
      if (t->inuse && t->helper == (uint32_t) (h - sh->helpers))
	{
	  if (live (t))
	    {
	      t->state = TS_KILLED;
	      sh->killed++;
	    }
	  t->inuse = 0;
	}
    }
  h->inuse = 0;
}

/* wait until every thread matching stops (state 3-5), up to 2 s */
static void
wait_ended (struct mthread *t)
{
  uint32_t ts[2] = { 0, 10000000 };
  for (int i = 0; i < 200 && live (t); i++)
    futex_wait (&t->state, t->state, ts);
}

static void
kill_thread (struct mthread *t)
{
  if (!live (t))
    return;
  struct mhelper *h = &sh->helpers[t->helper];
  if (t->tid > 0)
    lsys (NR_tgkill, (unsigned) h->pid, (unsigned) t->tid, SIGUSR1, 0);
  wait_ended (t);
  t->fwd = 0;				/* (1.18) a SWI it was waiting for: not now */
  if (live (t))
    {					/* never started, or stuck: mark it */
      t->state = TS_KILLED;
      sh->killed++;
    }
}

/* --- serving forwarded SWIs (the callback) -------------------------------- */

/* (level 13, as native 0.44) Can thread t's forwarded SWI be served in
   another task's turn? Only when it needs no Wimp context: one of RISC OS's
   own SWIs that doesn't depend on which task is paged in, with none of the
   registers it takes inside application space (&8000 to 512 MB), so it can't reach the
   task's memory through them. A value that only looks like an address
   makes it wait for its task's turn, as before. */
static void
note_wait (uint32_t swi, uint32_t why)
{
  for (int i = 0; i < 16; i++)
    if (sh->wait_n[i] == 0 || (sh->wait_swi[i] == swi && sh->wait_why[i] == why))
      {
	sh->wait_swi[i] = swi;
	sh->wait_why[i] = why;
	sh->wait_n[i]++;
	return;
      }
}

/* Stop threads: sel = a thread's handle, 0 the task's own, -1 all. -> how
   many. (MWC_Kill, and *MWCKill from 1.09) */
static uint32_t
kill_sel (uint32_t sel, uint32_t task)
{
  uint32_t k = 0;
  for (unsigned i = 0; i < MAXTHREADS; i++)
    {
      struct mthread *t = &sh->threads[i];
      if (!live (t))
	continue;
      if (sel == 0xFFFFFFFFu || (sel == 0 && t->task == task)
	  || sel == (uint32_t) t)
	{
	  kill_thread (t);
	  k++;
	}
    }
  return k;
}

/* --- (0.47) what the cores and threads are doing, from Linux -------------
   Native MWC measures each worker core and thread itself. Here the workers
   are Linux CPUs and the threads Linux threads, so the kernel's own figures
   are read: /proc/stat for each CPU's busy time, and each thread's
   /proc/<helper>/task/<tid>/stat for the CPU it last ran on, its CPU time
   and whether it's running. Jiffies are USER_HZ (100 a second). */
static char lx_buf[4096];

static int
lx_read (const char *path)
{
  int fd = lsys (NR_open, (unsigned) path, 0x80000 /* O_CLOEXEC */, 0, 0);
  if (fd < 0)
    return -1;
  int n = lsys (NR_read, fd, (unsigned) lx_buf, sizeof lx_buf - 1, 0);
  lsys (NR_close, fd, 0, 0, 0);
  if (n < 0)
    return -1;
  lx_buf[n] = 0;
  return n;
}

static char *
lx_dec (char *p, uint32_t v)
{
  char t[12];
  int n = 0;
  do
    t[n++] = '0' + v % 10;
  while ((v /= 10) != 0);
  while (n)
    *p++ = t[--n];
  return p;
}

static const char *
lx_num (const char *p, uint64_t *v)
{
  while (*p == ' ')
    p++;
  uint64_t x = 0;
  while (*p >= '0' && *p <= '9')
    x = x * 10 + (uint64_t) (*p++ - '0');
  *v = x;
  return p;
}

static uint64_t
lx_ticks (uint64_t jiffies)
{
  return jiffies * (sh->freq / 100);
}

/* worker core n (1 up) <-> Linux CPU number, as MWC_CurrentCore counts */
static int
lx_cpu_of_core (unsigned core)
{
  unsigned n = 0;
  for (unsigned c = 0; c < 128; c++)
    if (sh->wmask[c / 32] & (1u << (c % 32)))
      if (++n == core)
	return (int) c;
  return -1;
}

static uint32_t
lx_core_of_cpu (unsigned cpu)
{
  uint32_t core = 1;
  if (cpu >= 128 || !(sh->wmask[cpu / 32] & (1u << (cpu % 32))))
    return 0;
  for (unsigned c = 0; c < cpu; c++)
    if (sh->wmask[c / 32] & (1u << (c % 32)))
      core++;
  return core;
}

/* a /proc/.../stat line: state (field 3), utime + stime (14, 15),
   processor (39); 0 if it was read */
static int
lx_stat (const char *path, char *state, uint64_t *jiffies, uint32_t *cpu)
{
  if (lx_read (path) < 0)
    return -1;
  const char *p = lx_buf, *q = 0;
  for (; *p; p++)
    if (*p == ')')
      q = p;
  if (!q)
    return -1;
  p = q + 2;				/* field 3 */
  *state = *p;
  uint64_t v = 0, ut = 0, stt = 0;
  for (int f = 4; f <= 39 && *p; f++)
    {
      while (*p && *p != ' ')
	p++;
      p = lx_num (p, &v);
      if (f == 14)
	ut = v;
      else if (f == 15)
	stt = v;
      else if (f == 39)
	*cpu = (uint32_t) v;
    }
  *jiffies = ut + stt;
  return 0;
}

/* refresh a live thread's figures (a finished one keeps its last) */
static void
lx_thread (struct mthread *t)
{
  if (!t->inuse || t->tid <= 0 || !live (t))
    return;
  uint64_t now = read_cntvct ();	/* (1.18) once in 10 ms: !Cores asks three */
  if (t->lx_when && now - t->lx_when < sh->freq / 100)	/* times a second for each */
    return;
  t->lx_when = now;
  struct mhelper *h = &sh->helpers[t->helper];
  char path[64], *p = path;
  const char *a = "/proc/";
  while (*a)
    *p++ = *a++;
  p = lx_dec (p, (uint32_t) h->pid);
  for (a = "/task/"; *a; )
    *p++ = *a++;
  p = lx_dec (p, (uint32_t) t->tid);
  for (a = "/stat"; *a; )
    *p++ = *a++;
  *p = 0;
  char st = 0;
  uint64_t j = 0;
  uint32_t cpu = 0;
  if (lx_stat (path, &st, &j, &cpu) < 0)
    return;
  t->lx_core = lx_core_of_cpu (cpu);
  t->lx_time = lx_ticks (j);
  t->lx_running = st == 'R';
}

/* CPU n's busy time from /proc/stat (user, nice, system, irq, softirq,
   steal), in counter ticks */
static uint64_t
lx_cpu_busy (int cpu, int again)		/* again: as read for the last CPU */
{
  if (cpu < 0 || (!again && lx_read ("/proc/stat") < 0))
    return 0;
  char want[16], *w = want;
  *w++ = 'c'; *w++ = 'p'; *w++ = 'u';
  w = lx_dec (w, (uint32_t) cpu);
  *w++ = ' ';
  *w = 0;
  size_t wl = (size_t) (w - want);
  for (const char *p = lx_buf; *p; )
    {
      size_t k = 0;
      while (k < wl && p[k] == want[k])
	k++;
      if (k == wl)
	{
	  uint64_t f[8];
	  p += wl;
	  for (int i = 0; i < 8; i++)
	    p = lx_num (p, &f[i]);
	  return lx_ticks (f[0] + f[1] + f[2] + f[5] + f[6] + f[7]);
	}
      while (*p && *p != '\n')
	p++;
      if (*p)
	p++;
    }
  return 0;
}

static int needs_no_task_ (struct mthread *t, uint32_t *why);

/* (0.46) A file handle on a local disc filing system: a read or write on
   it can't wait for another task, a pipe's other end or the network, so it
   may be served in any task's turn. Core 0 asks FileSwitch each time
   (OS_Args 254: the handle's filing system, so a handle closed and reused
   for a pipe is seen), and keeps which filing systems are local discs by
   number (their names, from OS_FSControl 33, don't change). */
static uint8_t fs_local[256];		/* 0 not asked, 1 local disc, 2 not */
static uint32_t lh_last[5];		/* last check: handle, error?, status, info, answer */

static int
local_disc_handle (uint32_t handle)
{
  /* one string, not an array of pointers: the module's data isn't
     relocated, only its GOT */
  static const char names[] =
    "SDFS\0ADFS\0SCSI\0SCSIFS\0RAM\0RAMFS\0IXFS\0HostFS\0"
    "FAT32\0FAT32FS\0DOSFS\0";
  lh_last[0] = handle;
  lh_last[4] = 0;
  if (handle == 0 || handle > 255)
    return 0;
  regs r;
  r.r[0] = 254;
  r.r[1] = handle;
  oserror *e = swix_regs (0x09 /* OS_Args */, &r);
  lh_last[1] = e ? e->errnum : 0;
  lh_last[2] = r.r[0];
  lh_last[3] = r.r[2];
  if (e)
    return 0;				/* not open */
  if (r.r[0] & (1u << 11))		/* stream unallocated */
    return 0;
  unsigned fs = r.r[2] & 0xFF;
  if (fs == 0)
    return 0;
  if (fs_local[fs] == 0)
    {
      char name[32];
      regs q;
      q.r[0] = 33;
      q.r[1] = fs;
      q.r[2] = (uint32_t) name;
      q.r[3] = sizeof name;
      name[0] = 0;
      fs_local[fs] = 2;
      if (!swix_regs (0x29 /* OS_FSControl */, &q))
	for (const char *n = names; *n; n += strlen (n) + 1)
	  {
	    const char *a = name, *b = n;
	    while (*a && (*a | 0x20) == (*b | 0x20))	/* (0.47) either case */
	      a++, b++;
	    if (*a == 0 && *b == 0)
	      fs_local[fs] = 1;
	  }
      trace ("filing system local?", fs, fs_local[fs]);
    }
  lh_last[4] = fs_local[fs];
  return fs_local[fs] == 1;
}
static int
needs_no_task (struct mthread *t)
{
  uint32_t why = 99;
  int ok = needs_no_task_ (t, &why);
  if (!ok)
    note_wait (t->fwd_swi & ~(X_BIT | 0xFF000000u), why);
  return ok;
}

static int
needs_no_task_ (struct mthread *t, uint32_t *why)
{
  uint32_t swi = t->fwd_swi & ~(X_BIT | 0xFF000000u), r0 = t->fwd_r[0];
  int n;				/* the registers it takes */
  switch (swi)
    {
    case 0x42: case 0x51: n = 0; break;	/* ReadMonotonicTime, ReadMemMapInfo */
    case 0x6D:				/* (0.46) OS_PlatformFeatures 0, (0.46c) 34 */
      if (r0 != 0 && r0 != 34)
	return 0;
      n = 2;
      break;
    case 0x0A: case 0x0B:		/* (0.46) BGet, BPut: on a local disc */
      if (!local_disc_handle (t->fwd_r[1]))
	{
	  *why = 98;
	  return 0;
	}
      n = 2;
      break;
    case 0x07:				/* OS_Word 14 (read the clock) */
      if (r0 != 14)
	return 0;
      n = 2;
      break;
    case 0x2A:				/* ChangeDynamicArea: (0.46, as native
					   0.44a) only a program's own areas */
      if (r0 < 256 || r0 >= 0x80000000u)
	return 0;
      n = 2;
      break;
    case 0x09:				/* (0.46) OS_Args 0-3, 5, 6 on a local disc */
      if (r0 > 6 || r0 == 4 || !local_disc_handle (t->fwd_r[1]))
	{
	  *why = 98;
	  return 0;
	}
      n = 2;				/* (r2 is a value, not an address) */
      break;
    case 0x58: n = 3; break;		/* ReadSysInfo */
    case 0x23: case 0x24: n = 5; break;	/* Read/SetVarVal */
    case 0x0C:				/* (0.46) OS_GBPB 1-4 on a local disc */
      if (r0 < 1 || r0 > 4 || !local_disc_handle (t->fwd_r[1]))
	{
	  *why = 98;
	  return 0;
	}
      n = 5;
      break;
    case 0x66:				/* DynamicArea: (0.46) only 21/22 */
      if (r0 != 21 && r0 != 22)
	return 0;
      n = 4;
      break;
    case 0x29:				/* FSControl 37 */
      if (r0 != 37)
	return 0;
      n = 6;
      break;
    default:
      if (swi - 0x43040u >= 0x40u)	/* Territory_ */
	return 0;
      n = 5;
    }
  for (int i = 0; i < n; i++)
    if (t->fwd_r[i] >= 0x8000 && t->fwd_r[i] < 0x20000000u)
      {
	*why = (uint32_t) i;
	return 0;
      }
  return 1;
}

/* (1.29, from Strada; as native) A forwarded SWI failed with error E. A module
   (or the kernel) has one error block, or a few, and core 0 can put another
   error there before the thread has read this one: so it's copied, now, to a
   block of the thread's own. Not one the program passed in (OS_GenerateError and
   MessageTrans_ErrorLookup give it back), application memory, one of the
   thread's own already, or an address that can't be read. t->fwd_r still has
   the registers it called with. The thread's last four errors stay good. */
static uint32_t
own_error (struct mthread *t, uint32_t e)
{
  if (e < 0x20000000u || e - (uint32_t) t->ebuf < sizeof t->ebuf)
    return e;
  for (int i = 0; i < 10; i++)
    if (t->fwd_r[i] == e)
      return e;
  char *to = (char *) t->ebuf[t->enext & 3];
  uint32_t left = 4096 - (e & 4095), n = left < 255 ? left : 255;
  /* Linux copies it, so an address that isn't mapped is an answer, not a
     fault; in two parts, as it stops only between them */
  const uint32_t l[2] = { (uint32_t) to, 255 }, r[4] = { e, n, e + n, 255 - n };
  int got = lsys6 (sh->ros_pid, (unsigned) l, 1, (unsigned) r, n < 255 ? 2 : 1, 0,
		   NR_process_vm_readv);
  if (got == -38 || got == -1)		/* ENOSYS, EPERM: it is RISC OS's own */
    for (got = 0; got < 255 && (got <= 4 || to[got - 1]); got++)
      to[got] = ((const volatile char *) e)[got];
  if (got < 4)
    return e;
  to[got < 255 ? got : 255] = 0;
  t->enext = (t->enext + 1) & 3;
  return (uint32_t) to;
}

static uint32_t deferred_in;		/* (1.18) the task paged in at the last look */

/* (1.35) Has the program with this slot ended? RISC OS has closed the slot's
   file then. Only a plain "not there" counts. */
static int
slot_gone (uint32_t task)
{
  return task && !(task & 0x80000000u) && ros_fd_of (task) == -1;
}

/* (1.35) A program that crashed inside a SWI served for its thread ends
   without our exit handler, and one started from the desktop has a slot of
   its own: no later program starts in it, so nothing ended its helper, and
   its serve was never over (busy stayed set: no thread of any task was
   served again). Native ends such threads as the next program starts. */
static void
sweep_gone (void)
{
  if (busy && slot_gone (busy_in))
    serve_over (busy_in);
  for (unsigned i = 0; i < MAXHELPERS; i++)
    if (sh->helpers[i].inuse && slot_gone (sh->helpers[i].task))
      end_task (sh->helpers[i].task);
}

void
serve_callback (void)
{
  if (busy)
    {
      sh->cb_busy++;
      /* (1.35) a serve inside a serve, or one that never came back? Twice a
	 second, as it reads /proc */
      uint64_t t = read_cntvct ();
      if (t - busy_t < sh->freq / 2)
	return;
      busy_t = t;
      if (!slot_gone (busy_in))
	return;
      sweep_gone ();			/* its threads too: none may be served now */
      if (busy)
	return;
    }
  busy = 1;
  busy_in = 0;				/* not known yet (the last one's was here) */
  busy_t = read_cntvct ();
  uint64_t cb0 = read_cntvct ();
  sh->cb_runs++;
  uint32_t task = cur_task ();
  busy_in = task;
  sh->cb_ticks += read_cntvct () - cb0;
  if (sh->cb_runs < 50)
    trace ("callback: task/wimp", task, cur_wimp ());
  int left = 0;
  mwcl_pending = 0;
  sh->deferred = 0;
  deferred_in = task;
  dmb_ish ();
  for (unsigned i = 0; i < MAXTHREADS; i++)
    {
      struct mthread *t = &sh->threads[i];
      if (!t->inuse || t->fwd != 1)
	continue;
      if (!live (t))
	{				/* (1.18) killed while it waited: its SWI
					   isn't run, and it stays ended */
	  t->fwd = 0;
	  continue;
	}
      if (t->task != task && !needs_no_task (t))
	{
	  if (sh->cb_runs < 50)
	    trace ("waits for its task", t->task, t->fwd_swi);
	  struct mhelper *h = &sh->helpers[t->helper];
	  if (h->fwdword)
	    *(volatile uint32_t *) h->fwdword = 1;
	  left = 1;
	  continue;
	}
      /* as native: every forwarded SWI sets the task's forward word (a
	 Wimp_Poll poll word), whether or not it's served at once; UnixLib
	 uses a forwarded OS_ReadMonotonicTime to wake core 0 for an aux
	 thread's exit or signal */
      {
	struct mhelper *h = &sh->helpers[t->helper];
	if (h->fwdword)
	  *(volatile uint32_t *) h->fwdword = 1;
      }
      {
	uint64_t w = read_cntvct () - (((uint64_t) t->fwd_t0_hi << 32) | t->fwd_t0_lo);
	sh->fwd_wait += w;
	if (w > sh->fwd_maxwait)
	  sh->fwd_maxwait = w;
      }
      if (t->task != task)
	sh->any_turn++;
      regs r;
      for (int k = 0; k < 10; k++)
	r.r[k] = t->fwd_r[k];
      trace ("serve swi/r0", t->fwd_swi, r.r[0]);
      t->state = TS_FWDSERVE;
      uint32_t was = sh->serving;	/* (1.17) a serve can nest inside
					   another (a callback during a SWI) */
      sh->serving = (uint32_t) t;
      busy_in = task;
      uint32_t fl = t->fwd_fl;
      oserror *e = swix_serve (t->fwd_swi & ~X_BIT, &r, &fl);
      sh->serving = was;
      busy = 1;				/* (it may have ended a task: serve_over) */
      busy_in = task;			/* (1.35) and one nested in it had its own */
      if (!live (t) || t->fwd != 1)
	continue;			/* killed or freed by it: no answer to give */
      t->fwd_fl = fl;
      if (e)
	r.r[0] = own_error (t, (uint32_t) e);
      for (int k = 0; k < 10; k++)
	t->fwd_r[k] = r.r[k];
      t->fwd_v = e ? 1 : 0;
      sh->fwd_served++;
      dmb_ish ();
      t->fwd = 2;
      futex_wake (&t->fwd, 1);
    }
  /* (1.18) those wait for their own task: looked at again when another task
     is paged in, and at each tick. (mwcl_pending stayed set for them, so
     MWC_Core0Wait in another task came back at once, again and again.) */
  if (left)
    sh->deferred = 1;
  busy = 0;
}

/* (1.18) TASK ends. If a SWI was being served while it was paged in (its own
   threads' or another task's), that SWI never comes back: that serve is over
   (busy stayed set, and no thread of any task was served again). If it does
   come back, serve_callback sets busy again. */
static void
serve_over (uint32_t task)
{
  if (busy && busy_in == task)
    {
      struct mthread *t = thread_of (sh->serving);
      sh->serving = 0;
      busy = 0;
      mwcl_pending = 1;			/* the others': look again */
      /* (1.35) Never run that SWI again: it could crash the next program
	 too, if it's one that any task's turn will do. Its thread ends, as
	 on native. */
      if (t && t->fwd == 1)
	kill_thread (t);
    }
}

/* for the ticker (header.s) */
int
mwcl_pending_now (void)
{
  if (!sh)
    return 0;
  sh->ticks++;
  return sh->pending || sh->deferred || busy;	/* (1.35) busy: is that serve over? */
}

/* --- core 0's time per Wimp task ---------------------------------------------- */
static unsigned
c0_find (uint32_t h)
{
  for (unsigned i = 0; i < c0.n; i++)
    if (c0.e[i].h == h)
      return i;
  unsigned i;
  if (c0.n < C0_MAX)
    i = c0.n++;
  else
    {
      i = c0.next;
      c0.next = (c0.next + 1) & (C0_MAX - 1);
    }
  c0.e[i].h = h;
  c0.e[i].polls = 0;
  c0.e[i].t = 0;
  return i;
}

/* the time since the turn began to whoever had core 0 (the Wimp: nobody) */
static void
c0_close (uint64_t now)
{
  if (c0.st && c0.cur && now > c0.st)
    c0.e[c0_find (c0.cur)].t += now - c0.st;
}

void
filt_post (uint32_t task)
{
  uint64_t now = read_cntvct ();
  c0_close (now);
  c0.cur = task;
  c0.st = now;
  c0.e[c0_find (task)].polls++;
}

void
filt_pre (uint32_t task)
{
  (void) task;
  uint64_t now = read_cntvct ();
  c0_close (now);
  c0.cur = 0;
  c0.st = now;
}

/* a Wimp task has ended: forget it (handles are reused) */
static void
c0_forget (uint32_t task)
{
  if (((c0.cur ^ task) & 0xffff) == 0)
    {
      uint64_t now = read_cntvct ();
      c0_close (now);
      c0.cur = 0;
      c0.st = now;
    }
  for (unsigned i = 0; i < c0.n; i++)
    if (((c0.e[i].h ^ task) & 0xffff) == 0)
      {
	c0.e[i] = c0.e[--c0.n];
	if (c0.next >= c0.n)
	  c0.next = 0;
	break;
      }
}

extern void filt_post_v (void), filt_pre_v (void);

/* register the filters (at start, and when the FilterManager starts);
   on = 0 removes them */
static void
filters (int on)
{
  regs r;
  if (on && !filt_on)
    {
      r = (regs) {{ (unsigned) "MWC", (unsigned) filt_post_v, (unsigned) pw, 0, 0 }};
      if (swix_regs (0x42641 /* Filter_RegisterPostFilter */, &r))
	return;
      r = (regs) {{ (unsigned) "MWC", (unsigned) filt_pre_v, (unsigned) pw, 0 }};
      if (swix_regs (0x42640 /* Filter_RegisterPreFilter */, &r))
	{
	  r = (regs) {{ (unsigned) "MWC", (unsigned) filt_post_v, (unsigned) pw, 0, 0 }};
	  swix_regs (0x42643 /* Filter_DeRegisterPostFilter */, &r);
	  return;
	}
      filt_on = 1;
    }
  else if (!on && filt_on)
    {
      r = (regs) {{ (unsigned) "MWC", (unsigned) filt_post_v, (unsigned) pw, 0, 0 }};
      swix_regs (0x42643 /* Filter_DeRegisterPostFilter */, &r);
      r = (regs) {{ (unsigned) "MWC", (unsigned) filt_pre_v, (unsigned) pw, 0 }};
      swix_regs (0x42642 /* Filter_DeRegisterPreFilter */, &r);
      filt_on = 0;
    }
}

/* --- the module ------------------------------------------------------------- */
/* (0.47) MWC$Version, MWC$Level and MWC$Cores while MWC is loaded, so a
   !Run file, a launcher or a BASIC program can see MWC without a SWI (as
   native MWC). on = 0 removes them. */
static void
setvar (const char *name, const char *value, int on)
{
  regs v = {{ (unsigned) name, (unsigned) value,
	      on ? strlen (value) : (unsigned) -1, 0, 4 /* literal */ }};
  swix_regs (0x24 /* OS_SetVarVal */, &v);
}

static void
mwc_vars (int on)
{
  char ver[8], lev[4], cores[4];
  ver[0] = '0' + MWC_VERSION / 100;	/* (1.09) "1.09", as native */
  ver[1] = '.';
  ver[2] = '0' + (MWC_VERSION / 10) % 10;
  ver[3] = '0' + MWC_VERSION % 10;
  ver[4] = 0;
  lev[0] = '0' + MWC_LEVEL / 10;
  lev[1] = '0' + MWC_LEVEL % 10;
  lev[2] = 0;
  unsigned n = sh ? sh->workers + 1 : 1;
  if (n > 9)
    cores[0] = '0' + n / 10, cores[1] = '0' + n % 10, cores[2] = 0;
  else
    cores[0] = '0' + n, cores[1] = 0;
  setvar ("MWC$Version", ver, on);
  setvar ("MWC$Level", lev, on);
  setvar ("MWC$Cores", cores, on);
}

oserror *
mod_init (const char *tail, int instance, void *pwp)
{
  (void) tail;
  (void) instance;
  pw = pwp;
  /* (1.16) RISC OS on Linux has the IXSupport module (IXFS and
     IXSupport_LinuxSyscall). Without it this is native hardware: refuse
     before reading the address below, which there may not be mapped. */
  {
    regs m = {{ 18 /* OS_Module: look up */, (unsigned) "IXSupport" }};
    if (swix_regs (0x1E /* OS_Module */, &m))
      return ERR (e_notrol);
  }
  if (*(volatile uint32_t *) 0x20800038 != 0xEF000000u
      || *(volatile uint32_t *) 0x2080003C != 0xE12FFF1Eu)
    return ERR (e_notrol);

  int fd = lsys (NR_memfd_create, (unsigned) "MWC shared", 1 /* CLOEXEC */, 0, 0);
  if (fd < 0)
    return ERR (e_mem);
  unsigned size = (sizeof (struct mshared) + 4095) & ~4095u;
  lsys (NR_ftruncate, (unsigned) fd, size, 0, 0);
  int a = lsys6 (0, size, 3 /* RW */, 1 /* MAP_SHARED */, (unsigned) fd, 0, NR_mmap2);
  uint32_t mst[26] = { 0 };		/* struct stat64 (104 bytes) */
  lsys (NR_fstat64, (unsigned) fd, (unsigned) mst, 0, 0);
  lsys (6 /* close */, (unsigned) fd, 0, 0, 0);
  if (a < 0 && a > -4096)
    return ERR (e_mem);
  sh = (struct mshared *) a;
  memset (sh, 0, sizeof *sh);
  sh->mdev = mst[0];
  /* the helpers' own stacks (fork copies it: one is enough) */
  int st = lsys6 (0, 65536, 3, 0x22 /* MAP_PRIVATE|ANON */, (unsigned) -1, 0, NR_mmap2);
  if (st < 0 && st > -4096)
    return ERR (e_mem);
  helper_stack = (void *) st;

  sh->ros_pid = lsys (NR_getpid, 0, 0, 0, 0);
  {
    regs v = {{ (unsigned) "MWC$Trace", 0, (unsigned) -1, 0, 0 }};
    swix_regs (0x23 /* OS_ReadVarVal: exists? */, &v);
    sh->trace = v.r[2] != 0;
  }
  sh->freq = read_cntfrq ();
  uint64_t c = read_cntvct ();
  regs r = {{ 0 }};
  swix_regs (0x42 /* OS_ReadMonotonicTime */, &r);
  sh->anchor_lo = (uint32_t) c;
  sh->anchor_hi = (uint32_t) (c >> 32);
  sh->anchor_cs = r.r[0];
  uint32_t mask[4] = { 0, 0, 0, 0 };
  int n = lsys (NR_sched_getaffinity, 0, sizeof mask, (unsigned) mask, 0);
  unsigned cpus = 0;
  for (int i = 0; i < (n > 0 ? n / 4 : 0); i++)
    for (uint32_t m = mask[i]; m; m &= m - 1)
      cpus++;
  sh->workers = cpus > 1 ? cpus - 1 : 1;
  /* as native: core 0 (the first CPU) is RISC OS's, and the threads run on
     the others (each helper sets its affinity to these) */
  for (int i = 0; i < 4; i++)
    sh->wmask[i] = mask[i];
  if (cpus > 1)
    for (int i = 0; i < 4; i++)
      if (sh->wmask[i])
	{
	  sh->wmask[i] &= sh->wmask[i] - 1;	/* drop the lowest */
	  break;
	}

  /* SIGUSR2 from a helper = IRQ device 524 */
  r = (regs) {{ 0, 0, 0, 0, 0, 0, 0, 0, 1, 3 }};	/* OS_Hardware 1: HAL_IRQClear */
  if (!swix_regs (OS_Hardware, &r))
    {
      mwcl_halclear = r.r[0];
      mwcl_halclear_sb = r.r[1];
    }
  r = (regs) {{ 524, (unsigned) irq524_handler, (unsigned) pw }};
  if (!swix_regs (0x4B /* OS_ClaimDeviceVector */, &r))
    {
      r = (regs) {{ 524, 0, 0, 0, 0, 0, 0, 0, 0, 1 }};	/* HAL_IRQEnable */
      swix_regs (OS_Hardware, &r);
      irq_on = 1;
    }
  r = (regs) {{ 1, (unsigned) ticker, (unsigned) pw }};	/* every 2 cs */
  if (!swix_regs (0x3C /* OS_CallEvery */, &r))
    ticker_on = 1;
  else
    trace ("OS_CallEvery refused", r.r[0], 0);
  filters (1);
  mwc_vars (1);
  return 0;
}

oserror *
mod_final (int fatal)
{
  /* (1.24) fatal too (*RMKill, or RMLoad over us), as native: a live program's
     exit handler is in this module, so it would crash as it ends. A program
     has gone, with only its helper left, if RISC OS has closed its slot. */
  for (unsigned i = 0; i < MAXHELPERS; i++)
    if (sh && sh->helpers[i].inuse
	&& (!fatal || ros_fd_of (sh->helpers[i].task) != -1))
      return ERR (e_inuse);
  if (sh)
    for (unsigned i = 0; i < MAXHELPERS; i++)
      if (sh->helpers[i].inuse)
	end_task (sh->helpers[i].task);
  regs r;
  if (ticker_on)
    {
      r = (regs) {{ (unsigned) ticker, (unsigned) pw }};
      swix_regs (0x3D /* OS_RemoveTickerEvent */, &r);
    }
  if (irq_on)
    {
      r = (regs) {{ 524, 0, 0, 0, 0, 0, 0, 0, 0, 2 }};	/* HAL_IRQDisable */
      swix_regs (OS_Hardware, &r);
      r = (regs) {{ 524, (unsigned) irq524_handler, (unsigned) pw }};
      swix_regs (0x4C /* OS_ReleaseDeviceVector */, &r);
    }
  filters (0);
  mwc_vars (0);
  return 0;
}

/* (b88) MWC's exit handler on the task paged in (h's), as native's
   chain_exit: its threads end at OS_Exit even if it isn't a Wimp task, and
   a Wimp task's threads can outlive its Wimp_CloseDown, as on one core. */
extern void exit_v (void);

static int
exit_is_ours (struct mhelper *h)
{
  regs r = {{ 11, 0, 0, 0 }};
  if (swix_regs (0x40 /* OS_ChangeEnvironment */, &r))
    return 0;
  return r.r[1] == (unsigned) exit_v && r.r[2] == (unsigned) &h->oldexit;
}

static void
chain_exit (struct mhelper *h)
{
  if (exit_is_ours (h))
    return;
  regs r = {{ 11, (unsigned) exit_v, (unsigned) &h->oldexit, 0 }};
  if (swix_regs (0x40, &r))
    return;
  h->oldexit = r.r[1];
  h->oldr12 = r.r[2];
  h->exitset = 1;
}

/* put the replaced handler back, if ours is still the current one */
static void
unchain_exit (struct mhelper *h)
{
  if (!h || !h->exitset || !exit_is_ours (h))
    return;
  regs r = {{ 11, h->oldexit, h->oldr12, 0 }};
  swix_regs (0x40, &r);
  h->exitset = 0;
}

void
mod_service (regs *r)
{
  if (r->r[1] == 0x87)			/* Service_FilterManagerInstalled */
    filters (1);
  else if (r->r[1] == 0x88)		/* Service_FilterManagerDying */
    filt_on = 0;
  else if (r->r[1] == 0x53 && r->r[0] == 0)	/* Service_WimpCloseDown: r2 task */
    {
      c0_forget (r->r[2]);
      /* r0 <> 0 is Wimp_Initialise by a program run from task r2: that task
	 isn't ending (native MWC ignores it too). The task ending is the
	 one paged in; the Wimp handle only if its slot can't be found. */
      uint32_t task = cur_task ();
      struct mhelper *ch = helper_of_task (task);
      if (ch && ch->exitset && exit_is_ours (ch))
	{
	  /* (b88) it goes on running: keep its threads till it exits */
	  ch->wimp = 0;
	  ch->wimp_sure = 0;
	  sh->kept_cd++;
	}
      else if (ch)
	end_task (task);
      else
	{
	serve_over (task);		/* (1.18) */
	for (unsigned i = 0; i < MAXHELPERS; i++)
	  if (sh->helpers[i].inuse && sh->helpers[i].wimp == r->r[2]
	      && (sh->helpers[i].task & 0x80000000u))
	    end_task (sh->helpers[i].task);
	}
    }
  else if (r->r[1] == 0x2A)		/* (1.18) Service_NewApplication */
    {
      /* as native: another program is about to run in this task's slot. If
	 the last one left without MWC's exit handler (UnixLib puts the old
	 one back first), its helper is still here, and the new program's
	 threads would run in it, with the last one's mappings. Not a task
	 parked by its owner (system, vfork). */
      int any = 0;
      for (unsigned i = 0; i < MAXHELPERS; i++)
	any |= sh->helpers[i].inuse;
      if (any)
	{
	  uint32_t task = cur_task ();
	  struct mhelper *nh = helper_of_task (task);
	  if (!nh)
	    serve_over (task);		/* (1.35) it crashed serving another's thread */
	  else if (!nh->parked)
	    end_task (task);
	  sweep_gone ();		/* (1.35) and programs that have gone */
	}
    }
  else if (r->r[1] == 0x91)		/* Service_DynamicAreaRemove */
    {
      /* each helper drops its mapping of the area before anything can
	 make a new one at the same place */
      for (unsigned i = 0; i < MAXHELPERS; i++)
	if (sh->helpers[i].inuse && sh->helpers[i].pid > 0)
	  helper_cmd (&sh->helpers[i], CMD_REVALIDATE, 0);
    }
}

static void
copy_name (char *d, const char *s)
{
  int i = 0;
  if (s)
    for (; i < 15 && (unsigned char) s[i] >= 32; i++)
      d[i] = s[i];
  d[i] = 0;
}

oserror *
mod_swi (unsigned n, regs *r)
{
  struct mthread *t;
  trace ("core-0 SWI/r0", n, r->r[0]);
  /* Serve forwarded SWIs here too: a program waiting on core 0 in a loop of
     MWC calls (UnixLib's big-lock wait calls MWC_ThreadInfo) may not return
     to user mode in a way that runs our callback on RISC OS on Linux, and
     the thread it waits for may be waiting on core 0. Native MWC serves
     them in such waits too. */
  if (mwcl_pending || (sh->deferred && !busy && cur_task () != deferred_in))
    serve_callback ();
  switch (n)
    {
    case 0:				/* Info */
      r->r[0] = MWC_VERSION;
      r->r[1] = sh->workers;
      r->r[2] = sh->freq;
      r->r[3] = sh->anchor_lo;
      r->r[4] = sh->anchor_hi;
      r->r[5] = sh->anchor_cs;
      r->r[6] = 1;			/* the thread pointer: TPIDRURW (TPIDRURO is
					   the HAL's vcpu on RISC OS on Linux) */
      r->r[7] = MWC_CHUNK;
      r->r[8] = MWC_LEVEL;
      r->r[9] = (uint32_t) &sh->serving;
      return 0;

    case 1:				/* ThreadCreate */
      {
	uint32_t task = cur_task ();
	struct mhelper *h = helper_of_task (task);
	if (!h)
	  h = start_helper (task);
	if (!h)
	  return ERR (e_helper);
	chain_exit (h);
	t = 0;
	for (unsigned i = 0; i < MAXTHREADS; i++)
	  if (!sh->threads[i].inuse)
	    {
	      t = &sh->threads[i];
	      break;
	    }
	if (!t)
	  return ERR (e_toomany);
	memset (t, 0, sizeof *t);
	t->inuse = 1;
	t->task = task;
	t->wimp = cur_wimp ();
	h->wimp = t->wimp;
	t->helper = (uint32_t) (h - sh->helpers);
	t->entry = r->r[0];
	t->arg = r->r[1];
	t->sp = r->r[2];
	t->tp = r->r[4];
	t->parent = sh->serving;
	if (r->r[3] & 1)
	  t->ptag = r->r[5];
	if (r->r[3] & 2)
	  copy_name (t->name, (const char *) r->r[6]);
	uint64_t c = read_cntvct ();
	t->made_lo = (uint32_t) c;
	t->made_hi = (uint32_t) (c >> 32);
	t->state = TS_QUEUED;
	h->nthreads++;
	sh->created++;
	int cr = helper_cmd (h, CMD_CREATE, (uint32_t) t);
	if (cr < 0)
	  {
	    t->inuse = 0;
	    h->nthreads--;
	    sh->created--;
	    trace ("create failed sp/err", t->sp, (uint32_t) cr);
	    if (cr == -ESRCH)
	      end_task (task);
	    return cr == -EFAULT ? ERR (e_notshared) : ERR (e_helper);
	  }
	r->r[0] = (uint32_t) t;
	trace ("create entry/sp", t->entry, t->sp);
	return 0;
      }

    case 2:				/* ThreadExit: aux only */
      return ERR (e_auxonly);

    case 3:				/* FutexWait on core 0 */
      r->r[0] = 2;
      return 0;

    case 4:				/* FutexWake */
      {
	int k = futex_wake ((volatile uint32_t *) r->r[0], (int) r->r[1]);
	sh->futex_wakes++;
	r->r[0] = k < 0 ? 0 : (uint32_t) k;
	return 0;
      }

    case 5:				/* Yield: nothing on core 0 */
      return 0;

    case 6:				/* ThreadInfo */
      if (!(t = thread_of (r->r[0])))
	return ERR (e_nothread);
      r->r[0] = t->state;
      r->r[1] = t->result;
      r->r[2] = t->fault_kind;
      r->r[3] = t->fsr;
      r->r[4] = t->far;
      r->r[5] = t->fpc;
      r->r[6] = t->slices;
      r->r[7] = 0;
      r->r[8] = (uint32_t) &t->state;
      return 0;

    case 7:				/* ThreadFree */
      if (!(t = thread_of (r->r[0])))
	return ERR (e_nothread);
      if (live (t))
	return ERR (e_notfinished);
      /* (1.21) a faulted thread sets its state, then tells its task: not
	 gone before that (0.2 s at most: its helper may have been killed) */
      dmb_ish ();
      for (int i = 0; i < 200 && t->ending; i++)
	{
	  uint32_t ts[2] = { 0, 1000000 };
	  futex_wait (&t->ending, 1, ts);
	}
      t->inuse = 0;
      return 0;

    case 8:				/* Kill: handle, 0 this task's, -1 all */
      r->r[0] = kill_sel (r->r[0], cur_task ());
      return 0;

    case 9:				/* Park */
    case 10:				/* Resume */
      {
	struct mhelper *h = helper_of_task (cur_task ());
	if (h && h->pid > 0)
	  {
	    h->parked = n == 9;
	    lsys (NR_kill, (unsigned) h->pid, n == 9 ? SIGSTOP : SIGCONT, 0, 0);
	  }
	if (n == 9)
	  r->r[0] = 0;
	return 0;
      }

    case 11:				/* TaskExit */
      {
	uint32_t task = cur_task ();
	unchain_exit (helper_of_task (task));
	end_task (task);
      }
      return 0;

    case 12:				/* Refresh: nothing (the slot is shared) */
      return 0;

    case 13:				/* SetFaultWord */
      {
	uint32_t task = cur_task ();
	struct mhelper *h = helper_of_task (task);
	if (!h)
	  h = start_helper (task);
	if (h)
	  h->faultword = r->r[0];
	return 0;
      }

    case 14:				/* ReadCounter */
      {
	uint64_t c = read_cntvct ();
	r->r[0] = (uint32_t) c;
	r->r[1] = (uint32_t) (c >> 32);
	r->r[2] = sh->freq;		/* (level 15) its rate */
	return 0;
      }

    case 15:				/* ReadStats */
      {
	uint32_t need = 80 + 32 * sh->workers;
	if (r->r[1] >= need)
	  {
	    uint32_t *b = (uint32_t *) r->r[0];
	    memset (b, 0, need);
	    uint64_t c = read_cntvct ();
	    uint32_t lv = 0, tasks = 0;
	    for (unsigned i = 0; i < MAXTHREADS; i++)
	      lv += live (&sh->threads[i]);
	    for (unsigned i = 0; i < MAXHELPERS; i++)
	      tasks += sh->helpers[i].inuse;
	    b[0] = MWC_LEVEL; b[1] = sh->workers; b[2] = sh->freq;
	    b[3] = (uint32_t) c; b[4] = (uint32_t) (c >> 32);
	    b[5] = lv; b[6] = sh->created; b[7] = sh->finished;
	    b[8] = sh->killed; b[9] = sh->faulted;
	    b[10] = sh->futex_sleeps; b[11] = sh->futex_wakes; b[12] = sh->futex_timeouts;
	    b[13] = sh->fwd_sent; b[14] = sh->fwd_served; b[15] = tasks;
	    /* (0.47) each worker core, from Linux: its CPU's busy time, and
	       the MWC thread running on it if any */
	    for (unsigned i = 0; i < MAXTHREADS; i++)
	      lx_thread (&sh->threads[i]);
	    for (unsigned c = 1; c <= sh->workers; c++)
	      {
		uint32_t *o = &b[20 + (c - 1) * 8];
		uint64_t busy = lx_cpu_busy (lx_cpu_of_core (c), c > 1);
		o[2] = (uint32_t) busy;
		o[3] = (uint32_t) (busy >> 32);
		for (unsigned i = 0; i < MAXTHREADS; i++)
		  {
		    struct mthread *u = &sh->threads[i];
		    if (u->inuse && live (u) && u->lx_running && u->lx_core == c)
		      {
			o[0] = 1;
			o[1] = (uint32_t) u;
			break;
		      }
		  }
	      }
	  }
	r->r[0] = need;
	return 0;
      }

    case 16:				/* EnumThreads */
      {
	unsigned i = 0;
	if (r->r[0])
	  {
	    if (!(t = thread_of (r->r[0])))
	      return ERR (e_nothread);
	    i = (unsigned) (t - sh->threads) + 1;
	  }
	for (; i < MAXTHREADS && !sh->threads[i].inuse; i++)
	  ;
	if (i >= MAXTHREADS)
	  {
	    r->r[0] = 0;
	    return 0;
	  }
	t = &sh->threads[i];
	r->r[0] = (uint32_t) t;
	r->r[1] = t->helper + 1;
	r->r[2] = t->wimp;
	r->r[3] = t->state;
	lx_thread (t);			/* (0.47) from Linux */
	r->r[4] = t->lx_core ? t->lx_core : (uint32_t) -1;
	r->r[5] = (uint32_t) t->lx_time;
	r->r[6] = (uint32_t) (t->lx_time >> 32);
	r->r[7] = 0;
	r->r[8] = t->slices;
	return 0;
      }

    case 17:				/* SetThreadName */
      {
	uint32_t h = r->r[0] ? r->r[0] : sh->serving;
	if (!(t = thread_of (h)))
	  return ERR (e_nothread);
	copy_name (t->name, (const char *) r->r[1]);
	return 0;
      }

    case 18:				/* ReadThread */
      {
	uint32_t need = 80 + 8 * sh->workers;
	if (!(t = thread_of (r->r[0])))
	  return ERR (e_nothread);
	if (r->r[2] >= need)
	  {
	    uint32_t *b = (uint32_t *) r->r[1];
	    memset (b, 0, need);
	    b[0] = (uint32_t) t; b[1] = t->helper + 1; b[2] = t->wimp;
	    lx_thread (t);		/* (0.47) from Linux: its time goes to the
					   core it was last on */
	    b[3] = t->state; b[4] = t->lx_core ? t->lx_core : (uint32_t) -1; b[5] = t->parent;
	    b[8] = (uint32_t) t->lx_time; b[9] = (uint32_t) (t->lx_time >> 32);
	    if (t->lx_core >= 1 && t->lx_core <= sh->workers)
	      {
		b[20 + 2 * (t->lx_core - 1)] = (uint32_t) t->lx_time;
		b[21 + 2 * (t->lx_core - 1)] = (uint32_t) (t->lx_time >> 32);
	      }
	    b[6] = t->ptag; b[7] = t->tp; b[10] = t->made_lo; b[11] = t->made_hi;
	    b[13] = t->slices; b[14] = t->result; b[15] = t->fault_kind;
	    memcpy (&b[16], t->name, 16);
	  }
	r->r[0] = need;
	return 0;
      }

    case 19:				/* ReadCore0 */
      /* (0.47) per Wimp task from the Wimp filters (as native), the current
	 turn included (so words 6/7 are 0); the Wimp's and idle time is the
	 counter less the RISC OS thread's CPU time from Linux (it sleeps when
	 idle), so core 0's load shows */
      {
	uint32_t need = 32 + 16 * c0.n;
	if (r->r[1] >= need)
	  {
	    uint32_t *b = (uint32_t *) r->r[0];
	    memset (b, 0, 32);
	    uint64_t now = read_cntvct ();
	    char path[48], *p = path, st = 0;
	    const char *a = "/proc/self/task/";
	    while (*a)
	      *p++ = *a++;
	    p = lx_dec (p, (uint32_t) sh->ros_pid);
	    for (a = "/stat"; *a; )
	      *p++ = *a++;
	    *p = 0;
	    uint64_t j = 0, busy;
	    uint32_t cpu = 0;
	    busy = lx_stat (path, &st, &j, &cpu) == 0 ? lx_ticks (j) : 0;
	    uint64_t idle = now > busy ? now - busy : 0;
	    b[0] = c0.n;
	    b[1] = c0.cur;
	    b[2] = (uint32_t) now; b[3] = (uint32_t) (now >> 32);
	    b[4] = (uint32_t) idle; b[5] = (uint32_t) (idle >> 32);
	    for (unsigned i = 0; i < c0.n; i++)
	      {
		uint64_t t = c0.e[i].t;
		if (c0.cur && c0.e[i].h == c0.cur && c0.st && now > c0.st)
		  t += now - c0.st;
		b[8 + i * 4] = c0.e[i].h;
		b[9 + i * 4] = (uint32_t) t;
		b[10 + i * 4] = (uint32_t) (t >> 32);
		b[11 + i * 4] = c0.e[i].polls;
	      }
	  }
	r->r[0] = need;
      }
      return 0;

    case 20:				/* CacheOp: coherent; check the op */
      if (r->r[0] > 2 && r->r[0] != 4)	/* (1.20, level 17) 4: every core's L1 */
	return ERR (e_badop);
      return 0;

    case 21:				/* Core0Wait */
      {
	volatile uint32_t *w = (volatile uint32_t *) r->r[0];
	uint64_t dl = ((uint64_t) r->r[3] << 32) | r->r[2];
	uint32_t ts[2] = { 0, 10000000 };	/* at most 10 ms, then "look again" */
	int timed = 0;
	if (dl)
	  {
	    uint64_t now = read_cntvct ();
	    if (now >= dl)
	      {
		r->r[0] = 4;
		return 0;
	      }
	    uint32_t t2[2];
	    ticks_to_ts (dl - now, t2);
	    if (t2[0] == 0 && t2[1] < ts[1])
	      {
		ts[1] = t2[1];
		timed = 1;
	      }
	  }
	if (mwcl_pending)
	  {
	    r->r[0] = 3;
	    return 0;
	  }
	/* wait on the caller's word and on MWC's "a forward waits" word
	   together (futex_waitv), so a forward wakes core 0 at once rather
	   than through SIGUSR2, the HAL's interrupt and a callback */
	if (!no_waitv)
	  {
	    struct { uint64_t val, uaddr; uint32_t flags, res; } wv[2] = {
	      { r->r[1], (uint32_t) w, 2 /* FUTEX_32 */, 0 },
	      { 0, (uint32_t) &sh->pending, 2, 0 } };
	    uint32_t now64[4], abs64[4];
	    lsys (403 /* clock_gettime64 */, 1, (unsigned) now64, 0, 0);
	    uint64_t ns = (uint64_t) now64[2] + ts[1];
	    uint64_t sec = (((uint64_t) now64[1] << 32) | now64[0]) + ts[0] + ns / 1000000000u;
	    ns %= 1000000000u;
	    abs64[0] = (uint32_t) sec; abs64[1] = (uint32_t) (sec >> 32);
	    abs64[2] = (uint32_t) ns; abs64[3] = 0;
	    int e = lsys6 ((unsigned) wv, 2, 0, (unsigned) abs64, 1 /* MONOTONIC */, 0, 449);
	    if (e != -38 /* ENOSYS */)
	      {
		if (e == 1 || mwcl_pending)
		  r->r[0] = 3;		/* a forward: serve it (next MWC call) */
		else
		  r->r[0] = e == 0 ? 0 : e == -EAGAIN ? 1 : (e == -ETIMEDOUT && timed) ? 4 : 3;
		if (mwcl_pending)
		  serve_callback ();
		return 0;
	      }
	    no_waitv = 1;
	  }
	int e = futex_wait (w, r->r[1], ts);
	r->r[0] = e == 0 ? 0 : e == -EAGAIN ? 1 : (e == -ETIMEDOUT && timed) ? 4 : 3;
	return 0;
      }

    case 22:				/* ThreadSuspend: r1 bit 0 = look again */
      {
	if (!(t = thread_of (r->r[0])))
	  return ERR (e_nothread);
	if (!live (t))
	  return ERR (e_ended);
	if (sh->serving == (uint32_t) t && !(r->r[1] & 1) && 0)
	  return ERR (e_self);
	if (!(r->r[1] & 1))
	  {
	    if (t->susp_count == 0 && t->tid > 0)
	      {
		t->susp_state = 1;	/* (1.18: before the count, for a thread
					   still in its last suspension) */
		dmb_ish ();
		t->susp_count = 1;
		lsys (NR_tgkill, (unsigned) sh->helpers[t->helper].pid,
		      (unsigned) t->tid, SIGUSR2, 0);
	      }
	    else
	      t->susp_count++;
	  }
	if (t->susp_state != 2)
	  {
	    uint32_t ts[2] = { 0, 2000000 };	/* up to 2 ms now */
	    futex_wait (&t->susp_state, t->susp_state, ts);
	  }
	r->r[0] = t->susp_state == 2 ? (uint32_t) t->ctx : 0;
	return 0;
      }

    case 23:				/* ThreadResume */
      if (!(t = thread_of (r->r[0])))
	return ERR (e_nothread);
      if (t->susp_count && --t->susp_count == 0)
	{
	  dmb_ish ();
	  t->resume++;
	  futex_wake (&t->resume, 0x7FFFFFFF);
	}
      return 0;

    case 24:				/* SetForwardWord */
      {
	uint32_t task = cur_task ();
	struct mhelper *h = helper_of_task (task);
	if (!h)
	  h = start_helper (task);
	if (h)
	  {
	    h->fwdword = r->r[0];
	    h->fwd_ok = 0;
	  }
	return 0;
      }

    case 25:				/* CurrentCore: core 0 */
      r->r[0] = 0;
      r->r[1] = 0;
      return 0;

    case 26:				/* SetFaultEntry (level 14) */
      {
	uint32_t task = cur_task ();
	struct mhelper *h = helper_of_task (task);
	if (!h)
	  h = start_helper (task);
	if (h)
	  h->fentry = r->r[0];
	return 0;
      }

    case 27:				/* ResumeContext: aux threads only */
      return ERR (e_notaux);

    case 28:				/* (1.17) SetPriority (level 16) */
      {
	/* r0 the thread (0: the calling aux thread), r1 -16 to 15, or
	   &80000000 to read -> r0 the old one. Linux schedules these threads,
	   so a priority is kept for MWC_SetPriority to report, and a negative
	   one also lowers the thread's Linux nice value (4 per step, up to 19:
	   one step of nice is too weak to show). A positive one would need
	   privileges to raise: it runs at nice 0, as normal threads do. */
	uint32_t h = r->r[0] ? r->r[0] : sh->serving;
	if (!h)
	  return ERR (e_notaux);	/* 0 from core 0: as native */
	if (!(t = thread_of (h)))
	  return ERR (e_nothread);
	int32_t old = t->prio, p = (int32_t) r->r[1];
	if (r->r[1] != 0x80000000u)
	  {
	    if (p < -16 || p > 15)
	      return ERR (e_badprio);
	    set_prio (t, p);
	  }
	r->r[0] = (uint32_t) old;
	return 0;
      }
    }
  return ERR (e_unknown);
}

/* (1.09) *MWCKill <handle> | all, as native */
static oserror *
cmd_kill (const char *tail)
{
  uint32_t sel = 0;
  int digits = 0;
  while (*tail == ' ')
    tail++;
  if ((tail[0] | 0x20) == 'a' && (tail[1] | 0x20) == 'l'
      && (tail[2] | 0x20) == 'l')
    sel = 0xFFFFFFFFu;
  else
    {
      if (*tail == '&')
	tail++;
      for (;; tail++, digits++)
	{
	  char c = *tail | 0x20;
	  if (*tail >= '0' && *tail <= '9')
	    sel = sel * 16 + (*tail - '0');
	  else if (c >= 'a' && c <= 'f')
	    sel = sel * 16 + (c - 'a' + 10);
	  else
	    break;
	}
      if (!digits || sel == 0)
	{
	  write0 ("Syntax: *MWCKill <handle> | all");
	  newline ();
	  return 0;
	}
    }
  uint32_t k = kill_sel (sel, 0);
  write0 ("MWC: ");
  write_dec (k);
  write0 (k == 1 ? " thread stopped" : " threads stopped");
  newline ();
  return 0;
}

/* (names inline, not pointers: the module framework only relocates the
   GOT, so a table of string pointers would hold link-time addresses) */
static const char na_cmd[10][14] = {
  "", "", "MWCWatchdog", "MWCProbe", "MWCHist", "MWCWatch", "MWCDoorbell",
  "MWCClockHold", "MWCVoltage", "MWCClockCap"
};

oserror *
mod_command (int index, const char *tail, int argc)
{
  if (index == 1)
    return cmd_kill (tail ? tail : "");
  if (index >= 2 && index <= 9)
    {
      /* (1.09) native MWC's hardware commands: accepted, and say why
	 they aren't needed here (Linux runs the cores and their speed) */
      write0 ("MWC: *");
      write0 (na_cmd[index]);
      write0 (" is for native MWC's hardware; on RISC OS on Linux, Linux runs the cores, so it does nothing here");
      newline ();
      return 0;
    }
  if (argc >= 1 && tail && (tail[0] | 0x20) == 'r')
    {
      /* (0.47) *MWCInfo reset, as native: the forward timings and the
	 "waiting for their task's turn" list start again */
      sh->fwd_wait = sh->fwd_total = sh->fwd_maxwait = 0;
      sh->fwd_timed = 0;
      sh->cb_runs = 0;
      sh->cb_ticks = 0;
      sh->any_turn = 0;
      sh->syncs = sh->range_syncs = 0;
      sh->sync_ticks = 0;
      for (int i = 0; i < 16; i++)
	sh->wait_swi[i] = sh->wait_why[i] = sh->wait_n[i] = 0;
      write0 ("MWC: forward timings cleared");
      newline ();
      return 0;
    }
  write0 ("MWC 1.35 (RISC OS on Linux): ");
  write_dec (sh->workers);
  write0 (" worker cores (Linux threads in a helper process per task), counter ");
  write_dec (sh->freq);
  write0 (" Hz");
  newline ();
  write0 ("  threads made ");
  write_dec (sh->created);
  write0 (", finished ");
  write_dec (sh->finished);
  write0 (", killed ");
  write_dec (sh->killed);
  write0 (", faulted ");
  write_dec (sh->faulted);
  write0 (" (handed to the thread ");
  write_dec (sh->fdeliv);
  write0 ("); kept past Wimp_CloseDown till exit ");
  write_dec (sh->kept_cd);
  write0 ("; futex sleeps ");
  write_dec (sh->futex_sleeps);
  write0 (", wakes ");
  write_dec (sh->futex_wakes);
  write0 (", timeouts ");
  write_dec (sh->futex_timeouts);
  write0 ("; SWIs sent to core 0 ");
  write_dec (sh->fwd_sent);
  write0 (", served ");
  write_dec (sh->fwd_served);
  newline ();
  if (sh->lf_handle)
    {
      /* (0.47, native b86) the last thread fault that ended its thread */
      write0 ("  last thread fault: &");
      write_hex8 (sh->lf_handle);
      write0 (", ");
      switch (sh->lf_kind)	/* (no pointer tables: data isn't relocated) */
	{
	case 1: write0 ("undefined instruction"); break;
	case 3: write0 ("prefetch abort"); break;
	case 4: write0 ("data abort"); break;
	case 6: write0 ("SWI from Thumb"); break;
	default: write0 ("kind "); write_dec (sh->lf_kind); break;
	}
      write0 (" at pc &");
      write_hex8 (sh->lf_pc);
      write0 (", address &");
      write_hex8 (sh->lf_far);
      write0 (", FSR &");
      write_hex8 (sh->lf_fsr);
      write0 ("; registers (r0-r12, sp, lr, pc, cpsr):");
      for (int i = 0; i < 17; i++)
	{
	  if ((i & 7) == 0)
	    {
	      newline ();
	      write0 ("   ");
	    }
	  write0 (" ");
	  write_hex8 (sh->lf_regs[i]);
	}
      newline ();
    }
  if (sh->fwd_timed)
    {
      uint32_t f = sh->freq / 1000000;	/* ticks per us */
      if (!f) f = 1;
      write0 ("  forward round trip ");
      write_dec ((uint32_t) (sh->fwd_total / sh->fwd_timed / f));
      write0 (" us average (to served: ");
      write_dec ((uint32_t) (sh->fwd_wait / sh->fwd_timed / f));
      write0 (" us, longest ");
      write_dec ((uint32_t) (sh->fwd_maxwait / f));
      write0 (" us); callbacks ");
      write_dec (sh->cb_runs);
      write0 (", finding the task ");
      write_dec ((uint32_t) (sh->cb_ticks / (sh->cb_runs ? sh->cb_runs : 1) / f));
      write0 (" us each; served in another task's turn (no Wimp context needed) ");
      write_dec (sh->any_turn);
      newline ();
    }
  if (sh->syncs || sh->range_syncs)
    {
      uint32_t f = sh->freq / 1000000;
      if (!f) f = 1;
      write0 ("  mapping syncs: full ");
      write_dec (sh->syncs);
      write0 (", by range ");
      write_dec (sh->range_syncs);
      write0 ("; ");
      write_dec ((uint32_t) (sh->sync_ticks / (sh->syncs + sh->range_syncs) / f));
      write0 (" us each on average");
      newline ();
    }
  if (sh->wait_n[0])
    {
      write0 ("  found waiting for their task's turn (SWI, why, times):");
      for (int i = 0; i < 16 && sh->wait_n[i]; i++)
	{
	  write0 (" &");
	  write_hex8 (sh->wait_swi[i]);
	  write0 (sh->wait_why[i] == 99 ? " not on the list x" : " r");
	  if (sh->wait_why[i] != 99)
	    {
	      write_dec (sh->wait_why[i]);
	      write0 (" in app space x");
	    }
	  write_dec (sh->wait_n[i]);
	  write0 (";");
	}
      newline ();
    }
  write0 ("  core 0: a call waits ");
  write_dec (sh->pending);
  write0 (" (for its task's turn ");
  write_dec (sh->deferred);
  write0 (")");
  write0 (", callback queued ");
  write_dec (mwcl_cb_pending);
  write0 (ticker_on ? ", ticker on, ticks " : ", ticker OFF, ticks ");
  write_dec (sh->ticks);
  write0 (irq_on ? ", IRQ 524 claimed" : ", IRQ 524 NOT claimed");
  write0 (", callbacks while busy ");
  write_dec (sh->cb_busy);
  newline ();
  write0 ("  dynamic areas mapped into helpers ");
  write_dec (sh->da_maps);
  write0 (", dropped ");
  write_dec (sh->da_dropped);
  write0 ("; private memory refused ");
  write_dec (sh->da_refused);
  write0 ("; resyncs on map generation ");
  write_dec (sh->gen_syncs);
  newline ();
  write0 ("  Linux calls (IXSupport_LinuxSyscall) made in helpers ");
  write_dec (sh->lsys_local);
  write0 (", sent to core 0 ");
  write_dec (sh->lsys_fwd);
  if (sh->lsys_fwd)
    {
      write0 (" (by number:");
      for (unsigned i = 0; i < 512; i++)
	if (sh->lsys_fwd_nr[i])
	  {
	    write0 (" ");
	    write_dec (i);
	    write0 (" x");
	    write_dec (sh->lsys_fwd_nr[i]);
	  }
      write0 (")");
    }
  if (sh->lsys_odd)
    {
      newline ();
      write0 ("  ... of which ");
      write_dec (sh->lsys_odd);
      write0 (" had r7 out of range (last r7 &");
      write_hex8 (sh->lsys_odd_r7);
      write0 (", SWI &");
      write_hex8 (sh->lsys_odd_swi);
      write0 (")");
    }
  newline ();
  for (unsigned i = 0; i < MAXHELPERS; i++)
    if (sh->helpers[i].inuse)
      {
	struct mhelper *h = &sh->helpers[i];
	write0 ("  helper ");
	write_dec (i + 1);
	write0 (": task &");
	write_hex8 (h->wimp);
	write0 (", Linux pid ");
	write_dec ((unsigned) h->pid);
	write0 (", threads made ");
	write_dec (h->nthreads);
	write0 (", areas mapped ");
	write_dec (h->maps);
	if (h->fwdword)
	  {
	    write0 (", forward word &");
	    write_hex8 (h->fwdword);
	    write0 (" = ");
	    write_dec (*(volatile uint32_t *) h->fwdword);
	  }
	newline ();
      }
  for (unsigned i = 0; i < MAXTHREADS; i++)
    if (sh->threads[i].inuse)
      {
	struct mthread *t = &sh->threads[i];
	write0 ("    thread &");
	write_hex8 ((uint32_t) t);
	write0 (" helper ");
	write_dec (t->helper + 1);
	write0 (" tid ");
	write_dec ((unsigned) t->tid);
	write0 (" state ");
	write_dec (t->state);
	if (t->name[0])
	  {
	    write0 (" \"");
	    write0 (t->name);
	    write0 ("\"");
	  }
	newline ();
      }
  return 0;
}
