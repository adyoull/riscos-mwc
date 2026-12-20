/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
/* MWC 0.01 test job: a futex mutex and condition-variable barrier (as gate
   5a), plus a SWI made through core 0, the thread pointer and the counter.
   Freestanding (no library). Multicore project, 2026-11-30. */
#define MWC 0x5B140                     /* ROOL allocation (17 Dec 2026; was the placeholder &5E700) */
#define X 0x20000
struct shared {
    int mutex, counter, arrived, cond;  /* 0, 4, 8, 12 */
    int nthreads, iters, spin;          /* 16, 20, 24 */
    int lockwaits;                      /* 28 */
    int after[16];                      /* 32 */
    int mono[16];                       /* 96: OS_ReadMonotonicTime, via core 0 */
    int tp[16];                         /* 160: TPIDRURO as the thread saw it */
    int cnt[16];                        /* 224: CNTVCT low word, read in user mode */
    int spins;                          /* 288: the spinner's loops */
    int stop;                           /* 292: writers stop when set */
};
struct targs { struct shared *sh; int id; volatile int *buf; int words; int passes; int sum; };

#define SVC(n) "svc " #n
static inline int futex_wait(int *a, int v)
{ register int r0 __asm__("r0") = (int)a; register int r1 __asm__("r1") = v;
  __asm__ volatile("svc %2" : "+r"(r0) : "r"(r1), "i"(X + MWC + 3) : "memory", "cc"); return r0; }
static inline int futex_wake(int *a, int n)
{ register int r0 __asm__("r0") = (int)a; register int r1 __asm__("r1") = n;
  __asm__ volatile("svc %2" : "+r"(r0) : "r"(r1), "i"(X + MWC + 4) : "memory", "cc"); return r0; }
static inline int futex_wait_dl(volatile int *a, int v, unsigned long long dl)
{ register int r0 __asm__("r0") = (int)a; register int r1 __asm__("r1") = v;
  register unsigned r2 __asm__("r2") = (unsigned)dl; register unsigned r3 __asm__("r3") = (unsigned)(dl >> 32);
  __asm__ volatile("svc %4" : "+r"(r0) : "r"(r1), "r"(r2), "r"(r3), "i"(X + MWC + 3) : "memory", "cc"); return r0; }
static inline unsigned long long cntv64(void)
{ unsigned lo, hi; __asm__ volatile("mrrc p15, 1, %0, %1, c14" : "=r"(lo), "=r"(hi)); return ((unsigned long long)hi << 32) | lo; }
static inline int via_r12(int num, int a0, int a1)
{ register int r0 __asm__("r0") = a0; register int r1 __asm__("r1") = a1; register int r12 __asm__("r12") = num;
  __asm__ volatile("svc 0x20071" : "+r"(r0), "+r"(r1), "+r"(r12) : : "memory", "cc", "r2", "r3"); return r0; }
static inline int via_r10(int num, int a0, int a1)
{ register int r0 __asm__("r0") = a0; register int r1 __asm__("r1") = a1; register int r10 __asm__("r10") = num;
  __asm__ volatile("svc 0x2006F" : "+r"(r0), "+r"(r1), "+r"(r10) : : "memory", "cc", "r2", "r3"); return r0; }
static inline int monotonic(void)
{ register int r0 __asm__("r0");
  __asm__ volatile("svc 0x20042" : "=r"(r0) : : "memory", "cc"); return r0; }
static inline int tpid(void)
{ int v; __asm__ volatile("mrc p15, 0, %0, c13, c0, 3" : "=r"(v)); return v; }
static inline int cntv(void)
{ unsigned lo, hi; __asm__ volatile("mrrc p15, 1, %0, %1, c14" : "=r"(lo), "=r"(hi)); return lo; }

static void lock(struct shared *sh)
{
    int *m = &sh->mutex, c = 0;
    if (__atomic_compare_exchange_n(m, &c, 1, 0, __ATOMIC_ACQUIRE, __ATOMIC_RELAXED))
        return;
    __atomic_fetch_add(&sh->lockwaits, 1, __ATOMIC_RELAXED);
    if (c != 2) c = __atomic_exchange_n(m, 2, __ATOMIC_ACQUIRE);
    while (c != 0) {
        futex_wait(m, 2);
        c = __atomic_exchange_n(m, 2, __ATOMIC_ACQUIRE);
    }
}
static void unlock(struct shared *sh)
{
    int *m = &sh->mutex;
    if (__atomic_fetch_sub(m, 1, __ATOMIC_RELEASE) != 1) {
        __atomic_store_n(m, 0, __ATOMIC_RELEASE);
        futex_wake(m, 1);
    }
}

__attribute__((used, section(".text.entry")))
int mjob(struct targs *a)
{
    struct shared *sh = a->sh;
    int id = a->id & 15;
    if (a->id == 92) {                  /* SWIs through OS_CallASWIR12 / OS_CallASWI */
        volatile int *out = a->buf;     /* [0] mono r12, [1] mono r10, [2] wait r12, [3] wait r10, [4] yield */
        int zero = 0;
        out[0] = via_r12(0x20042, 0, 0);                    /* XOS_ReadMonotonicTime: core 0 */
        out[1] = via_r10(0x20042, 0, 0);
        out[2] = via_r12(X + MWC + 3, (int)&zero, 1);       /* XMWC_FutexWait, value differs: 1 here */
        out[3] = via_r10(X + MWC + 3, (int)&zero, 1);
        out[4] = via_r12(X + MWC + 5, 0, 0) + 100;          /* XMWC_Yield */
        return 92;
    }
    if (a->id == 94) {                  /* spawner: makes a named child (through core 0), then spins until stop */
        volatile int *sp = a->buf;      /* [0] entry, [1] child args, [2] child stack, [3] name, [4] tag */
        register int r0 __asm__("r0") = sp[0]; register int r1 __asm__("r1") = sp[1];
        register int r2 __asm__("r2") = sp[2]; register int r3 __asm__("r3") = 3;
        register int r4 __asm__("r4") = 0; register int r5 __asm__("r5") = sp[4];
        register int r6 __asm__("r6") = sp[3];
        __asm__ volatile("svc %7" : "+r"(r0) : "r"(r1), "r"(r2), "r"(r3), "r"(r4), "r"(r5), "r"(r6),
                         "i"(X + MWC + 1) : "memory", "cc");
        a->sum = r0;                    /* the child's handle */
        { register int q0 __asm__("r0") = 0; register int q1 __asm__("r1") = sp[5];   /* rename myself */
          __asm__ volatile("svc %2" : "+r"(q0) : "r"(q1), "i"(X + MWC + 17) : "memory", "cc"); a->words = q0; }
        while (!__atomic_load_n(&sh->stop, __ATOMIC_ACQUIRE))
            a->passes++;
        return 94;
    }
    if (a->id == 93)                    /* read *buf (a PROT_NONE guard page) */
        a->sum = *(volatile int *)a->buf;
    if (a->id == 99)                    /* the crasher: an unmapped address */
        *(volatile int *)0x1FFF0000 = 1;
    if (a->id == 98)                    /* the spinner: until it's killed */
        for (;;) __atomic_fetch_add(&sh->spins, 1, __ATOMIC_RELAXED);
    if (a->id >= 80 && a->id < 94) {   /* TPIDRURW kept per thread across yields */
        int bad = 0;
        for (int i = 0; i < a->words; i++) {
            unsigned want = 0x51000000u + (a->id << 16) + i, got;
            __asm__ volatile("mcr p15, 0, %0, c13, c0, 2" : : "r"(want));
            if (i & 1) { register int r0 __asm__("r0");
                __asm__ volatile("svc %1" : "=r"(r0) : "i"(X + MWC + 5) : "memory", "cc"); }
            else for (volatile int k = 0; k < 2000; k++) ;
            __asm__ volatile("mrc p15, 0, %0, c13, c0, 2" : "=r"(got));
            if (got != want) bad++;
        }
        a->passes = bad;
        return a->id;
    }
    if (a->id == 95) {                  /* timed wait on *buf (value 0), timeout words ticks */
        unsigned long long t0 = cntv64();
        unsigned long long dl = a->words < 0 ? t0 - 1000 : t0 + (unsigned)a->words;
        a->passes = futex_wait_dl(a->buf, 0, dl);
        a->sum = (int)(cntv64() - t0);
        return 95;
    }
    if (a->id >= 96 && a->id < 98) {
        volatile int *b = a->buf;
        int n = a->words;
        if (a->id == 97) {              /* reader: sum a region once */
            int s = 0;
            for (int i = 0; i < n; i++) s += b[i];
            a->sum = s;
            return 97;
        }
        while (!__atomic_load_n(&sh->stop, __ATOMIC_ACQUIRE)) {   /* writer */
            for (int i = 0; i < n; i++) b[i] = b[i] + 1;
            a->passes++;
        }
        return 96;
    }
    for (int i = 0; i < sh->iters; i++) {
        lock(sh);
        volatile int v = sh->counter;
        for (volatile int k = 0; k < sh->spin; k++) ;
        sh->counter = v + 1;
        unlock(sh);
    }
    lock(sh);                           /* barrier */
    sh->arrived++;
    if (sh->arrived == sh->nthreads) {
        __atomic_fetch_add(&sh->cond, 1, __ATOMIC_RELEASE);
        futex_wake(&sh->cond, 0x7fffffff);
    } else
        while (sh->arrived < sh->nthreads) {
            int seq = __atomic_load_n(&sh->cond, __ATOMIC_ACQUIRE);
            unlock(sh);
            futex_wait(&sh->cond, seq);
            lock(sh);
        }
    sh->after[id] = sh->counter;
    unlock(sh);
    sh->mono[id] = monotonic();
    sh->tp[id] = tpid();
    sh->cnt[id] = cntv();
    return a->id + 1000;
}
