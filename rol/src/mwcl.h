/* mwcl.h: MWC for RISC OS on Linux. Shared between the module (core 0, in
   the RISC OS process) and the helpers (one forked process per task with
   aux threads). The shared block is a memfd mapped MAP_SHARED at the same
   address in RISC OS and, by inheritance, in every helper.
   Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
#ifndef MWCL_H
#define MWCL_H

#include "mwtypes.h"
#include "cmodule.h"

#define MWC_VERSION	135		/* aligned with native MWC 1.35 (build 135;
				   since 1.05 the version is the build: 135 = 1.35) */
#define MWC_LEVEL	17
#define MWC_CHUNK	0x5B140u

#define MAXTHREADS	255
#define MAXHELPERS	32

/* Linux, 32-bit ARM EABI */
#define NR_exit		1
#define NR_read		3
#define NR_open		5
#define NR_close	6
#define NR_stat64	195
#define NR_fstat64	197
#define NR_getdents64	217
#define NR_fork		2
#define NR_getpid	20
#define NR_kill		37
#define NR_setpriority	97
/* (1.17) MWC priority to Linux nice: 4 nice steps a priority step, -16..15
   -> 19..-20. Below normal always works; above normal needs CAP_SYS_NICE or
   RLIMIT_NICE, and without them the thread runs at normal (nice 0). So does
   putting a lowered one back up (set_prio, below). */
#define mwcl_nice(p)	((p) >= 0 ? ((p) * 4 > 20 ? -20 : -(p) * 4) \
			 : -(p) * 4 > 19 ? 19 : -(p) * 4)
#define NR_wait4	114
#define NR_clone	120
#define NR_munmap	91
#define NR_ftruncate	93
#define NR_prctl	172
#define NR_rt_sigaction	174
#define NR_rt_sigprocmask 175
#define NR_mmap2	192
#define NR_gettid	224
#define NR_futex	240
#define NR_sched_getaffinity 242
#define NR_sched_setaffinity 241
#define NR_tgkill	268
#define NR_sched_yield	158
#define NR_cacheflush	0xf0002
#define NR_memfd_create	385
#define NR_close_range	436
#define NR_process_vm_readv  376
#define NR_process_vm_writev 377

#define SIGILL	4
#define SIGBUS	7
#define SIGKILL	9
#define SIGUSR1	10
#define SIGSEGV	11
#define SIGUSR2	12
#define SIGSTOP	19
#define SIGCONT	18
#define SIGSYS	31

#define EINTR	4
#define EAGAIN	11
#define EFAULT	14
#define ESRCH	3
#define ETIMEDOUT 110

#define FUTEX_WAIT	0
#define FUTEX_WAKE	1

#define PR_RISCOS_SWI	0x524f5301u
#define PR_RISCOS_UND	0x524f5302u

/* Thread states, as native MWC */
#define TS_QUEUED	0
#define TS_RUNNING	1
#define TS_FUTEX	2
#define TS_FINISHED	3
#define TS_KILLED	4
#define TS_FAULTED	5
#define TS_FWDWAIT	6
#define TS_FWDSERVE	7
#define TS_SUSPENDED	8

struct mthread {
  volatile uint32_t state;	/* futex word; MWC_ThreadInfo r8 points here */
  uint32_t result;
  uint32_t inuse;
  uint32_t task;		/* its task: the inode of its Wimp slot's file */
  uint32_t wimp;		/* Wimp task handle when made (for reports) */
  uint32_t helper;		/* index */
  volatile int32_t tid;
  uint32_t entry, arg, sp, tp;
  uint32_t parent, ptag;
  uint32_t fault_kind, fsr, far, fpc;
  volatile uint32_t fwd;	/* 0 none, 1 asked, 2 answered (futex word) */
  uint32_t fwd_swi;
  uint32_t fwd_r[10];
  uint32_t fwd_v;		/* V on return */
  uint32_t fwd_t0_lo, fwd_t0_hi;	/* counter when forwarded */
  volatile uint32_t susp_count;
  volatile uint32_t susp_state;	/* 0 running, 1 asked, 2 stopped (futex word) */
  volatile uint32_t resume;	/* futex word the suspended thread waits on:
				   (1.18) counts its resumes */
  uint32_t made_lo, made_hi;
  uint32_t slices;
  char name[16];
  uint32_t ctx[20];		/* r0-r15, CPSR, FPSCR (words 0-17) */
  uint64_t d[32];		/* D0-D31: ctx + 80 */
  uint32_t in_fault;		/* (level 14) writing its fault block: a fault now ends it */
  /* (0.47) from Linux's /proc/<helper>/task/<tid>/stat when last read: the
     core it was on (MWC numbering), its CPU time (counter ticks), and
     whether it was running */
  uint32_t lx_core, lx_running;
  uint64_t lx_time;
  uint64_t lx_when;		/* (1.18) the counter when that was read */
  volatile int32_t prio;	/* (1.17, level 16) MWC_SetPriority: -16 to 15, 0 normal */
  volatile int32_t nice;	/* (1.18) the nice value it has */
  uint32_t fwd_fl;		/* (1.18) the thread's CPSR in, the SWI's flags out (C) */
  volatile uint32_t ending;	/* (1.21) faulted: its task isn't told yet (MWC_ThreadFree waits) */
  uint32_t end_data[2];		/* ... what it's told: this handle, and 1 */
  uint32_t end_iov[8];		/* ... from where, to where (mwcl_end_fault) */
  uint32_t again_addr, again_pc, again_n; /* (1.27) an access tried again: where, and how often */
  uint64_t again_t0;		/* ... when last */
  uint32_t enext;		/* (1.29) the next of ... */
  uint32_t ebuf[4][64];		/* ... its own error blocks: a forwarded SWI's error is copied here */
};

struct mhelper {
  uint32_t inuse;
  uint32_t task;		/* the inode of the task's Wimp slot file: like native's
				   task id (its application space), not the Wimp
				   handle, which a child program has the parent's of
				   until it calls Wimp_Initialise */
  uint32_t wimp;		/* the latest Wimp task handle seen (for reports) */
  uint32_t wimp_sure;		/* wimp was read with this task paged in */
  int32_t pid;
  volatile uint32_t cmd;	/* futex word: bumped for each command */
  uint32_t cmd_type;
  uint32_t cmd_arg;
  volatile uint32_t cmd_done;	/* futex word: = cmd when done */
  volatile int32_t cmd_result;
  uint32_t faultword;		/* in the task's memory (shared slot) */
  uint32_t fentry;		/* (level 14) MWC_SetFaultEntry: user-mode fault routine */
  uint32_t fwdword;		/* in the RMA: set by the helper (if it shares the RMA) and on core 0 */
  uint32_t fwd_ok;		/* the helper can write fwdword: 0 not known, 1 yes, 2 no */
  uint32_t nthreads;
  volatile uint32_t ready;	/* the helper has started (futex word) */
  uint32_t maps;		/* dynamic areas it has mapped from RISC OS */
  /* (helper-local addresses, valid only in that helper process) */
  uint32_t gen_ptr;		/* its mapping of RISC OS's map generation word */
  volatile uint32_t gen_done;	/* the generation its watcher has synced to */
  uint32_t sync_buf;		/* sync_all's scratch memory */
  volatile uint32_t sync_lock;	/* futex lock: one sync_all at a time */
  uint32_t fdc_ino[16], fdc_fd[16];	/* RISC OS fd of a memory file, by inode */
  /* (b88) the task's exit handler MWC chained onto (exit_v reads these
     two in user mode, r12 = &oldexit) */
  uint32_t oldexit, oldr12, exitset;
  uint32_t parked;		/* (1.18) MWC_Park, till MWC_Resume */
};

#define CMD_CREATE	1
#define CMD_REVALIDATE	2	/* a dynamic area went: drop mappings RISC OS no longer has */

struct mshared {
  int32_t ros_pid;
  uint32_t freq;
  uint32_t anchor_lo, anchor_hi, anchor_cs;
  uint32_t workers;
  uint32_t mdev;		/* (1.24) st_dev of every memory file: an inode number
				   alone may be another file's, on a disc say */
  volatile uint32_t serving;	/* handle of the thread core 0 serves now */
  volatile uint32_t pending;	/* a forwarded SWI waits (here, not in the module's
				   statics: the helpers may not share the RMA) */
  volatile uint32_t deferred;	/* (1.18) one waits for its own task's turn */
  uint32_t created, finished, killed, faulted;
  uint32_t fdeliv;		/* (level 14) faults handed to the thread's own routine */
  uint32_t kept_cd;		/* (b88) tasks kept past Wimp_CloseDown till their exit */
  uint32_t futex_sleeps, futex_wakes, futex_timeouts;
  uint32_t fwd_sent, fwd_served;
  uint32_t trace;
  uint32_t da_maps, da_refused, da_dropped;
  uint32_t gen_syncs;
  uint64_t fwd_wait, fwd_total, fwd_maxwait, cb_ticks, sync_ticks;	/* forward timing (counter ticks) */
  uint32_t fwd_timed, syncs, cb_runs;
  uint32_t any_turn;
  uint32_t range_syncs;
  uint32_t ticks, cb_busy;
  uint32_t wait_swi[16], wait_why[16], wait_n[16];	/* forwards that had to wait for their task: SWI, why (register, or 99 not on the list), count */		/* resyncs of one range (ROM 5.31-36's ring) */		/* forwards served in another task's turn (level 13) */
  uint16_t tidx[32768];		/* tid -> thread index + 1 (helper's self()) */
  uint32_t lsys_local, lsys_fwd;
  uint32_t lsys_odd, lsys_odd_r7, lsys_odd_swi;	/* r7 out of range: count, last r7, its SWI */	/* IXSupport_LinuxSyscall: made in the helper, sent to core 0 */
  uint32_t lsys_fwd_nr[512];	/* sent to core 0, by Linux call number */		/* resyncs on RISC OS's map generation word */
  uint32_t wmask[4];		/* the worker CPUs: all RISC OS may use but the first */
  /* (0.47, native b86) the last thread fault that ended its thread, for
     *MWCInfo: handle, kind, FSR, FAR, pc, then r0-r15 and CPSR */
  uint32_t lf_handle, lf_kind, lf_fsr, lf_far, lf_pc;
  uint32_t lf_regs[17];
  uint64_t lf_time;

  struct mhelper helpers[MAXHELPERS];
  struct mthread threads[MAXTHREADS];
};

extern struct mshared *sh;		/* the shared block */
extern struct mthread *volatile mwcl_new_thread;
#define mwcl_pending (sh->pending)

/* header.s */
int lsys6 (unsigned a, unsigned b, unsigned c, unsigned d, unsigned e, unsigned f, int nr);
void mwcl_end (volatile uint32_t *state, uint32_t v) __attribute__ ((noreturn));
void mwcl_end_fault (volatile uint32_t *state, uint32_t v, int pid,
		     const uint32_t *iov, uint32_t n,
		     volatile uint32_t *ending) __attribute__ ((noreturn));
oserror *swix_serve (unsigned swi, regs *r, uint32_t *flags);
int mwcl_fork (void (*child) (void *), void *stack_top, void *arg);
int mwcl_clone (unsigned flags, void *sp, void *tls);
int mwcl_clone_fn (unsigned flags, void *sp, void (*fn) (void));
void mwcl_enter (uint32_t entry, uint32_t arg) __attribute__ ((noreturn));
uint64_t read_cntvct (void);
uint32_t read_cntfrq (void);
void save_vfp (void *d, uint32_t *fpscr);
void load_vfp (const void *d, uint32_t fpscr);
void dmb_ish (void);
void set_tpidrurw (uint32_t v);
extern char hswi_entry[], hsig_entry[], hsig_restorer[];
extern volatile uint32_t mwcl_cb_pending;	/* header.s: a callback is queued */

static inline int
lsys (int nr, unsigned a, unsigned b, unsigned c, unsigned d)
{
  return lsys6 (a, b, c, d, 0, 0, nr);
}

static inline int
futex_wake (volatile uint32_t *w, int n)
{
  return lsys (NR_futex, (unsigned) w, FUTEX_WAKE, (unsigned) n, 0);
}

/* wait while *w == v; ts = 0 or {sec, nsec}; returns 0, -EAGAIN, -ETIMEDOUT, -EINTR... */
static inline int
futex_wait (volatile uint32_t *w, uint32_t v, const uint32_t *ts)
{
  return lsys (NR_futex, (unsigned) w, FUTEX_WAIT, v, (unsigned) ts);
}

/* (1.18) Give a live thread the MWC priority P. An unprivileged process can
   lower a thread but not raise it again: then the thread stays as it is, and
   so does the priority MWC reports, rather than saying "normal" of a thread
   that still runs slowly. Above normal without the right to it, the thread
   runs at normal, as in 1.17. */
static inline void
set_prio (struct mthread *t, int32_t p)
{
  int32_t n = mwcl_nice (p);
  uint32_t s = t->state;
  if (t->tid <= 0 || (s >= TS_FINISHED && s <= TS_FAULTED))
    {					/* not started (thread_begin does it), or ended */
      t->prio = p;
      return;
    }
  if (n == t->nice || lsys (NR_setpriority, 0 /* PRIO_PROCESS: a tid */,
			    (unsigned) t->tid, (unsigned) n, 0) >= 0)
    {
      t->nice = n;
      t->prio = p;
    }
  else if (n < 0 && (t->nice == 0
		     || lsys (NR_setpriority, 0, (unsigned) t->tid, 0, 0) >= 0))
    {
      t->nice = 0;
      t->prio = p;
    }
}

/* the counter's ticks -> {sec, nsec} */
void ticks_to_ts (uint64_t ticks, uint32_t *ts);
/* OS_ReadMonotonicTime's centiseconds from the counter */
uint32_t cs_now (void);

/* trace to Linux stderr (the serial log), when the shared block's trace is on */
void trace (const char *s, uint32_t a, uint32_t b);

/* helper.c */
struct mline { uint32_t lo, hi, off; uint32_t ino; char shared; char memfd;
	       char slot; char mwc; char gen; char prot; };
/* each line of /proc/<pid>/maps (pid 0: self) until fn returns nonzero */
int maps_scan (int pid, int (*fn) (struct mline *, void *), void *ctx);
/* RISC OS's fd for the memory file with this inode, or -1 */
int ros_fd_of (uint32_t ino);
void helper_main (void *h) __attribute__ ((noreturn));



_Static_assert (__builtin_offsetof (struct mthread, d) - __builtin_offsetof (struct mthread, ctx) == 80, "ctx+80 = D0");
_Static_assert ((__builtin_offsetof (struct mthread, ctx) & 7) == 0, "ctx aligned");
#endif
