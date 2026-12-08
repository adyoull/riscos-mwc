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

static struct mhelper *me;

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

/* Is [lo, hi) inside one MAP_SHARED mapping of this process? A thread's
   stack and thread block must be: memory RISC OS has mapped privately (its
   ordinary dynamic areas, until the ROM gives them memfds) is a stale
   copy here, or isn't here at all if it came after the fork. Read from
   /proc/self/maps: "lo-hi perms offset dev inode path". */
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

static char mapsbuf[8192];

static int
shared_range (uint32_t lo, uint32_t hi)
{
  int fd = lsys (NR_open, (unsigned) "/proc/self/maps", 0, 0, 0);
  if (fd < 0)
    return -1;				/* can't tell: let it go */
  int found = 0, carry = 0;
  for (;;)
    {
      int n = lsys (NR_read, (unsigned) fd, (unsigned) (mapsbuf + carry),
		    sizeof mapsbuf - 1 - (unsigned) carry, 0);
      if (n <= 0)
	break;
      n += carry;
      mapsbuf[n] = 0;
      const char *line = mapsbuf, *end;
      while ((end = line), 1)
	{
	  while (*end && *end != '\n')
	    end++;
	  if (!*end)
	    break;			/* partial line: keep it */
	  const char *q = line;
	  unsigned a = hexval (&q);
	  q++;
	  unsigned b = hexval (&q);
	  q++;
	  if (lo >= a && hi <= b && hi > lo)
	    found = q[3] == 's' ? 1 : 2;
	  line = end + 1;
	}
      carry = (int) (mapsbuf + n - line);
      memmove (mapsbuf, line, (unsigned) carry);
      if (found)
	break;
    }
  lsys (NR_close, (unsigned) fd, 0, 0, 0);
  return found == 1;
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
	    unsigned cpu = 0;
	    lsys (345, (unsigned) &cpu, 0, 0, 0);	/* getcpu */
	    r[0] = cpu + 1;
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
      if (me && me->faultword)
	*(volatile uint32_t *) me->faultword = (uint32_t) t;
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
  me = (struct mhelper *) arg;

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
	  if (shared_range (t->sp - 64, t->sp) == 0
	      || (t->tp && shared_range (t->tp, t->tp + 4) == 0))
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
    done:
      me->cmd_result = res;
      dmb_ish ();
      me->cmd_done = seen;
      futex_wake (&me->cmd_done, 1);
    }
}
