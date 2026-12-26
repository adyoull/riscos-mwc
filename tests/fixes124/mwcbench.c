/* mwcbench: what MWC costs and how fast it answers, with threads made straight
   from its SWIs. mwcbench <results file>, or mwcbench x <file> (two copies at
   once: does each one's futex wake reach its own thread?).
   Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <swis.h>
#include <kernel.h>
#define M(n) (0x5B140 + (n))
typedef uint32_t u32; typedef uint64_t u64;
static inline u32 sw(u32 n, u32 *a, u32 *b, u32 c, u32 d)   /* V -> returns 1 */
{
    register u32 r0 __asm__("r0") = *a, r1 __asm__("r1") = *b, r2 __asm__("r2") = c, r3 __asm__("r3") = d, r12 __asm__("r12") = n | 0x20000; u32 v;
    __asm__ volatile("msr apsr_nzcvq, #0\n svc 0x20071\n movvs %0, #1\n movvc %0, #0" : "=&r"(v), "+r"(r0), "+r"(r1), "+r"(r2), "+r"(r3), "+r"(r12) : : "cc", "memory", "lr");
    *a = r0; *b = r1; return v;
}
static inline u32 s2(u32 n, u32 a, u32 b) { sw(n, &a, &b, 0, 0); return a; }
static inline u32 s3(u32 n, u32 a, u32 b, u32 c, u32 *err) { u32 v = sw(n, &a, &b, c, 0); *err = v ? *(u32 *)a : 0; return a; }
static inline u64 cnt(void) { u32 a = 0, b = 0; sw(M(14), &a, &b, 0, 0); return (u64)b << 32 | a; }
static inline u32 fwait(volatile u32 *w, u32 v) { u32 a = (u32)w, b = v; sw(M(3), &a, &b, 0, 0); return a; }
static inline u32 fwake(volatile u32 *w, u32 n) { return s2(M(4), (u32)w, n); }
static double hz; static FILE *f;
static u32 stk[8][2048] __attribute__((aligned(16)));
static u32 mk(int i, u32 (*fn)(u32), u32 arg)
{
    _kernel_swi_regs r; memset(&r, 0, sizeof r); r.r[0] = (int)fn; r.r[1] = (int)arg; r.r[2] = (int)&stk[i][2048];
    _kernel_oserror *e = _kernel_swi(M(1), &r, &r); if (e) { fprintf(f, "create: %s\n", e->errmess); fclose(f); exit(1); } return (u32)r.r[0];
}
static u32 state(u32 h) { _kernel_swi_regs r; r.r[0] = (int)h; if (_kernel_swi(M(6), &r, &r)) return 99; return (u32)r.r[0]; }
static void reap(u32 h) { while (state(h) < 3 || (state(h) > 5 && state(h) != 99)) ; s2(M(7), h, 0); }
static double us(u64 t) { return t * 1e6 / hz; }
static void put(const char *n, double v, const char *u) { fprintf(f, "%-46s %12.3f %s\n", n, v, u); }
static volatile u32 go, ack, w1, w2, stopf, cnta[4]; static volatile u64 when;
static u32 busy(u32 n) { u32 x = 1; for (u32 i = 0; i < n; i++) x = x * 1664525 + 1013904223; return x; }
static u32 t_busy(u32 n) { return busy(n); }
static u32 t_exit(u32 n) { return n; }
static u32 t_spin(u32 i) { while (!stopf) cnta[i]++; return 0; }
static u32 t_ping(u32 n) { for (u32 i = 0; i < n; i++) { while (w1 != 2 * i + 1) fwait(&w1, w1 == 2 * i + 1 ? 0xffffffff : w1); w1 = 2 * i + 2; fwake(&w1, 1); } return 0; }
static u32 t_pong(u32 n) { for (u32 i = 0; i < n; i++) { w1 = 2 * i + 1; fwake(&w1, 1); u32 v; while ((v = w1) != 2 * i + 2) fwait(&w1, v); } return 0; }
static u32 t_sleep(u32 n) { for (u32 i = 0; i < n; i++) { while (go == i) fwait(&go, i); when = cnt(); __asm__ volatile("dmb"); ack = i + 1; } return 0; }
static volatile u32 dn; static volatile u64 dt; static volatile u32 derr; static u32 pa, pb, pc, pop;
static u32 t_swi(u32 n) { u64 a = cnt(); for (u32 i = 0; i < n; i++) s2(0x51, 0, 0); dt = cnt() - a; dn = 1; fwake(&dn, 1); return 0; }
static u32 t_op(u32 n) { u32 bad = 0; u64 a = cnt(); for (u32 i = 0; i < n; i++) { u32 e; s3(pop, pa, pb, pc, &e); if (e) bad = e; } dt = cnt() - a; derr = bad; __asm__ volatile("dmb"); dn = 1; fwake(&dn, 1); return 0; }
static u32 t_ops(u32 n) { while (!stopf) { u32 e; s3(pop, pa, pb, pc, &e); cnta[n]++; } return 0; }
static void c0wait(volatile u32 *w) { while (!*w) { u32 a = (u32)w, b = 0; sw(M(21), &a, &b, 0, 0); } }
static void pause_us(double t) { u64 a = cnt(); while (us(cnt() - a) < t) ; }
static char sbuf[8 << 20] __attribute__((aligned(4096)));
static double wop(u32 op, u32 a, u32 b, u32 c, u32 n) { pop = op; pa = a; pb = b; pc = c; dn = 0; u32 h = mk(0, t_op, n); c0wait(&dn); reap(h); return us(dt) / n; }

static int xmain(const char *name)
{
    f = fopen(name, "w"); static const int msgs[] = { 0 }; int task, reason, block[64];
    _swix(Wimp_Initialise, _INR(0, 3) | _OUT(1), 310, 0x4B534154, "FutexTwo", msgs, &task);
    u32 h = mk(0, t_sleep, 1000000), lost = 0, n = 0; double worst = 0; u64 t0 = cnt();
    while (us(cnt() - t0) < 20e6) {
        u64 a = cnt(); while (us(cnt() - a) < 3000) _swix(Wimp_Poll, _INR(0, 1) | _OUT(0), 0, block, &reason);
        n++; go = n; fwake(&go, 1); a = cnt();
        while (ack != n && us(cnt() - a) < 100e3) _swix(Wimp_Poll, _INR(0, 1) | _OUT(0), 0, block, &reason);
        if (ack != n) { lost++; fwake(&go, 0x7fffffff); while (ack != n) _swix(Wimp_Poll, _INR(0, 1) | _OUT(0), 0, block, &reason); }
        else { double d = us(cnt() - a); if (d > worst) worst = d; }
    }
    fprintf(f, "%s: %u wakes, %u lost\n", lost ? "FAIL" : "PASS", (unsigned)n, (unsigned)lost); fclose(f);
    s2(M(8), h, 0); s2(M(7), h, 0); _swix(Wimp_CloseDown, _INR(0, 1), task, 0x4B534154); return 0;
}
int main(int argc, char **argv)
{
    u32 r2 = 1; _swix(M(14), _OUT(2), &r2); hz = r2;
    if (argc > 2 && argv[1][0] == 'x') return xmain(argv[2]);
    f = fopen(argc > 1 ? argv[1] : "BenchO", "w"); setvbuf(f, 0, _IOLBF, 512);
    static const int msgs[] = { 0 }; int task = 0, reason, block[64]; u32 e; unsigned seed = 1;
    _swix(Wimp_Initialise, _INR(0, 3) | _OUT(1), 310, 0x4B534154, "MWCBench", msgs, &task);
    { int v; _swix(M(0), _OUT(0), &v); fprintf(f, "MWC %d.%02d\n", v / 100, v % 100); }
    u64 a; double s, mx; u32 h[4];
    /* computing */
    a = cnt(); h[0] = mk(0, t_busy, 100000000); reap(h[0]); double one = us(cnt() - a);
    a = cnt(); for (int i = 0; i < 3; i++) h[i] = mk(i, t_busy, 100000000); for (int i = 0; i < 3; i++) reap(h[i]); put("compute, 3 threads over 1", 3 * one / us(cnt() - a), "x"); put("compute, 1 thread", one / 1000, "ms");
    /* threads made and ended */
    a = cnt(); for (int i = 0; i < 2000; i++) { h[0] = mk(0, t_exit, i); reap(h[0]); } put("make and end a thread", us(cnt() - a) / 2000, "us");
    /* futexes between two workers */
    w1 = 0; a = cnt(); h[0] = mk(0, t_ping, 50000); h[1] = mk(1, t_pong, 50000); reap(h[0]); reap(h[1]); put("futex there and back, two workers", us(cnt() - a) / 50000, "us");
    /* a wake from core 0 to an idle worker */
    for (int k = 0; k < 2; k++) {
        int n = k ? 30 : 3000; go = ack = 0; h[0] = mk(0, t_sleep, n); s = mx = 0; double w = 0; int late = 0; pause_us(3000);
        for (int i = 0; i < n; i++) { seed = seed * 1103515245 + 12345; pause_us(k ? 1300e3 : 200 + (seed >> 16) % 2000); u64 t = cnt(); go = i + 1; fwake(&go, 1); w += us(cnt() - t); while (ack != (u32)i + 1) ; double d = us(when - t); s += d; if (d > mx) mx = d; if (d > 500) late++; }
        put(k ? "wake, worker idle 1.3 s: mean" : "wake, worker idle 0.2-2 ms: mean", s / n, "us"); put("   longest", mx, "us"); put("   over 500 us", late, ""); if (!k) put("   the wake SWI itself, on core 0", w / n, "us"); reap(h[0]);
    }
    /* SWIs sent to core 0 */
    dn = 0; h[0] = mk(0, t_swi, 20000); c0wait(&dn); reap(h[0]); put("SWI sent to core 0", us(dt) / 20000, "us");
    /* cache operations */
    char *hp = malloc((8 << 20) + 4096); hp = (char *)(((u32)hp + 4095) & ~4095u); memset(hp, 1, 8 << 20); memset(sbuf, 1, sizeof sbuf);
    int bad = 0;
#define C0(nm, n, op, p, len) do { a = cnt(); for (int i = 0; i < n; i++) { s3(M(20), op, (u32)(p), (u32)(p) + (len), &e); if (e) bad = e; } put(nm, us(cnt() - a) / n, "us"); if (bad) fprintf(f, "   error &%x\n", (unsigned)bad), bad = 0; } while (0)
    C0("CacheOp clean 4 KB, core 0, heap", 5000, 1, hp, 4096); C0("CacheOp clean 4 KB, core 0, slot", 5000, 1, sbuf, 4096); C0("CacheOp clean 8 MB, core 0, slot", 20, 1, sbuf, 8 << 20);
    put("CacheOp clean 4 KB, worker", wop(M(20), 1, (u32)sbuf, (u32)sbuf + 4096, 5000), "us"); put("CacheOp clean 8 MB, worker", wop(M(20), 1, (u32)sbuf, (u32)sbuf + (8 << 20), 20), "us"); if (derr) fprintf(f, "   error &%x\n", (unsigned)derr);
    a = cnt(); u32 l1f = 0; for (int i = 0; i < 500; i++) { s3(M(20), 4, 0, 0, &e); if (e) l1f++; } put("CacheOp 4 (every L1), workers idle", us(cnt() - a) / 500, "us"); put("   failed", l1f, "of 500");
    /* code syncs on a worker */
    put("code sync 4 KB, worker", wop(0x6E, 1, (u32)hp, (u32)hp + 4095, 5000), "us"); put("code sync 1 MB, worker", wop(0x6E, 1, (u32)hp, (u32)hp + (1 << 20) - 1, 30), "us"); put("code sync 8 MB, worker", wop(0x6E, 1, (u32)hp, (u32)hp + (8 << 20) - 1, 10), "us"); put("code sync, whole form, worker", wop(0x6E, 0, 0, 0, 500), "us");
    /* every L1 while a worker syncs 8 MB of code */
    pop = 0x6E; pa = 1; pb = (u32)hp; pc = (u32)hp + (8 << 20) - 1; stopf = 0; h[0] = mk(0, t_ops, 0); s = mx = 0; l1f = 0; pause_us(3000);
    for (int i = 0; i < 300; i++) { pause_us(700 + i % 7 * 100); u64 t = cnt(); s3(M(20), 4, 0, 0, &e); double d = us(cnt() - t); s += d; if (d > mx) mx = d; if (e) l1f++; } stopf = 1; reap(h[0]);
    put("CacheOp 4 while a worker syncs 8 MB: mean", s / 300, "us"); put("   longest", mx, "us"); put("   failed", l1f, "of 300");
    /* stopping threads */
    stopf = 0; h[0] = mk(0, t_spin, 0); s = mx = 0; pause_us(3000);
    for (int i = 0; i < 500; i++) { seed = seed * 1103515245 + 12345; pause_us(300 + (seed >> 16) % 900); u64 t = cnt(); u32 c = s3(M(22), h[0], 0, 0, &e); while (!c && !e) c = s3(M(22), h[0], 1, 0, &e); double d = us(cnt() - t); s += d; if (d > mx) mx = d; s2(M(23), h[0], 0); }
    put("suspend a running thread: mean", s / 500, "us"); put("   longest", mx, "us");
    s = mx = 0; int kf = 0; for (int i = 0; i < 20; i++) { h[1] = mk(1, t_spin, 1); pause_us(3000); u64 t = cnt(); s3(M(8), h[1], 0, 0, &e); double d = us(cnt() - t); s += d; if (d > mx) mx = d; if (e) kf++; reap(h[1]); }
    put("kill one thread, another busy: mean", s / 20, "us"); put("   longest", mx, "us"); put("   gave an error", kf, "of 20"); stopf = 1; reap(h[0]);
    /* polling */
    a = cnt(); u32 np = 0; mx = 0; while (us(cnt() - a) < 3e6) { u64 t = cnt(); _swix(Wimp_Poll, _INR(0, 1) | _OUT(0), 0, block, &reason); double d = us(cnt() - t); if (d > mx) mx = d; np++; } put("polls a second", np / 3.0, ""); put("   longest poll", mx / 1000, "ms");
    /* good memory: not touched since the poll; and grown while a thread ran */
    int nl = 0; for (int i = 0; i < 20; i++) { _swix(Wimp_Poll, _INR(0, 1) | _OUT(0), 0, block, &reason); s3(M(20), 1, (u32)sbuf + (4 << 20), (u32)sbuf + (4 << 20) + 65536, &e); if (e) nl++; } put("CacheOp on good memory after a poll: refused", nl, "of 20");
    { int own = 0, got = 0; _swix(Wimp_SlotSize, _INR(0, 1) | _OUT(0), -1, -1, &own); int ng = 0, nw = 0; u32 base = 0x8000 + own;
      for (int i = 0; i < 20; i++) { stopf = 0; h[0] = mk(0, t_spin, 0); pause_us(2000); int want = own + (i + 1) * 65536; _swix(Wimp_SlotSize, _INR(0, 1) | _OUT(0), want, -1, &got); if (got < want) break; u32 p = base + i * 65536; memset((void *)p, i, 65536);
        /* (a thread made now would get a new table: use one that waits) */ stopf = 1; reap(h[0]); }
      go = ack = 0; pop = M(20); static u32 (*fn)(u32) = t_op; (void)fn;
      extern u32 t_late(u32); u32 hl = mk(2, t_late, 20); pause_us(2000); u32 b2 = base + 20 * 65536;
      for (int i = 0; i < 20; i++) { int want = own + (21 + i) * 65536; _swix(Wimp_SlotSize, _INR(0, 1) | _OUT(0), want, -1, &got); if (got < want) { fprintf(f, "no slot\n"); break; } u32 p = b2 + i * 65536; memset((void *)p, i, 65536); pa = 1; pb = p; pc = p + 65536; dn = 0; go = i + 1; fwake(&go, 1); c0wait(&dn); if (derr) ng++; nw++; }
      reap(hl); put("CacheOp, worker, on memory just grown: refused", ng, "of 20"); _swix(Wimp_SlotSize, _INR(0, 1) | _OUT(0), own, -1, &got); (void)nw; }
    fprintf(f, "end\n"); fclose(f); _swix(Wimp_CloseDown, _INR(0, 1), task, 0x4B534154); return 0;
}
u32 t_late(u32 n) { for (u32 i = 0; i < n; i++) { while (go == i) fwait(&go, i); u32 e; s3(M(20), pa, pb, pc, &e); derr = e; __asm__ volatile("dmb"); dn = 1; fwake(&dn, 1); } return 0; }
