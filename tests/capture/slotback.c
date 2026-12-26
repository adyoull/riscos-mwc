/* slotback: does a program that gives slot memory back, after its MWC threads
   have ended, get past it? MWC 1.18 to 1.21 stop it. slotback <file> <n>:
   n = 0 grow, give back; 1 the same with a thread made between (a new table);
   2 grow, a thread, give back twice.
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

static int slot(int n) { int got = 0; _swix(Wimp_SlotSize, _INR(0, 1) | _OUT(0), n, -1, &got); return got; }
static void one(void) { u32 h = mk(0, t_exit, 0); reap(h); }
int main(int argc, char **argv)
{
    u32 r2 = 1; _swix(M(14), _OUT(2), &r2); hz = r2; int n = argc > 2 ? atoi(argv[2]) : 0, v = 0;
    f = fopen(argv[1], "w"); setvbuf(f, 0, _IOLBF, 512); _swix(M(0), _OUT(0), &v);
    int own = slot(-1); fprintf(f, "MWC %d.%02d, case %d, slot %d\n", v / 100, v % 100, n, own);
    one(); int g = own + (n == 2 ? 131072 : 65536); if (slot(g) < g) { fprintf(f, "no memory\n"); return 1; }
    if (n) one();
    fprintf(f, "before\n");
    if (n == 2) { slot(own + 65536); fprintf(f, "after the first\n"); }
    slot(own); fprintf(f, "after\n"); fclose(f); return 0;
}
