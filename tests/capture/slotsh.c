/* slotsh: the application slot grows and shrinks at random while threads on
   MWC's cores fill and check it, and the task polls. slotsh <seconds> <file> [threads]
   Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <pthread.h>
#include <stdatomic.h>
#include <time.h>
#include <swis.h>
int __dynamic_no_da = 1;
#include "core0.h"
static core0_t ca, cb;
extern int pthread_attr_setmwc_np(pthread_attr_t *, int);
#define MB (1u << 20)
#define W (MB / 4)
static uint32_t *base; static atomic_int n, stop, bad, gen; static atomic_int seen[3]; static atomic_uint passes;
static uint32_t mark[256];
static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec / 1e9; }
static void *work(void *a)
{
    unsigned id = (unsigned)(uintptr_t)a;
    while (!stop) {
        int g = gen, m = n; seen[id] = g;
        for (int i = id; i < m && !stop && gen == g; i += 3) {
            uint32_t *p = base + i * W;
            for (unsigned w = 0; w < W; w += 16) { if (p[w] != (mark[i] ^ w)) bad++; p[w] = mark[i] ^ w; }
            passes++;
        }
        if (gen != g || m <= (int)id) { struct timespec t = { 0, 200000 }; nanosleep(&t, 0); }
    }
    return 0;
}
static int slot(int want) { int cur = -1; _swix(Wimp_SlotSize, _INR(0, 1) | _OUT(0), want, -1, &cur); return cur; }
int main(int argc, char **argv)
{
    double secs = argc > 1 ? atof(argv[1]) : 30; FILE *f = fopen(argc > 2 ? argv[2] : "SlotShO", "w"); setvbuf(f, 0, _IOLBF, 512);
    static const int msgs[] = { 0 }; int task = 0, reason, block[64];
    if (_swix(Wimp_Initialise, _INR(0, 3) | _OUT(1), 310, 0x4B534154, "SlotShrink", msgs, &task)) return 1;
    int own = slot(-1); base = (uint32_t *)(0x8000 + ((own + MB) & ~(MB - 1)));
    int first = (int)((char *)base - (char *)0x8000);
    int nt = argc > 3 ? atoi(argv[3]) : 3;
    pthread_t t[3]; pthread_attr_t at; pthread_attr_init(&at); pthread_attr_setmwc_np(&at, 1);
    for (int i = 0; i < nt; i++) if (pthread_create(&t[i], &at, work, (void *)(uintptr_t)i)) fprintf(f, "no thread\n");
    unsigned seed = 12345, grows = 0, shrinks = 0, refused = 0, nohand = 0, twice = 0; double t0 = now(), worst = 0, last = t0; int most = 0, wgrew = 0, wto = 0, up = 0;
    while (now() - t0 < secs) {
        seed = seed * 1103515245 + 12345; int target = (seed >> 16) % 160, cur = n; up = target - cur;
        if (target < cur) {                 /* threads off the blocks first */
            n = target; gen++; double w = now();
            for (int i = 0; i < nt; i++) while (seen[i] != gen) { if (now() - w > 5) { nohand++; break; } struct timespec z = { 0, 500000 }; nanosleep(&z, 0); }
            slot(first + target * (int)MB); shrinks++; if (target > 8 && (seed >> 28 & 1)) { target -= 8; n = target; gen++; double w2 = now(); for (int i = 0; i < nt; i++) while (seen[i] != gen) { if (now() - w2 > 5) { nohand++; break; } struct timespec z = { 0, 500000 }; nanosleep(&z, 0); } slot(first + target * (int)MB); twice++; }
        } else if (target > cur) {
            int got = slot(first + target * (int)MB);
            if (got < first + target * (int)MB) { refused++; slot(first + cur * (int)MB); }
            else { for (int i = cur; i < target; i++) { mark[i] = seed ^ (i << 20); uint32_t *p = base + i * W; for (unsigned w = 0; w < W; w += 16) p[w] = mark[i] ^ w; } n = target; gen++; grows++; if (target > most) most = target; }
        }
        for (int k = 0; k < 5; k++) { c0_read(&ca); double c = now(); _swix(Wimp_Poll, _INR(0, 1) | _OUT(0), 0, block, &reason); double d = now() - c; if (d > 1) { c0_read(&cb); fprintf(f, "%.1f s: poll %d after a change of %d MB (to %d) took %.0f ms, reason %d\n", now() - t0, k, up, (int)n, d * 1000, reason); c0_diff(f, &ca, &cb); } if (d > worst) worst = d, wgrew = up, wto = n; }
        if (now() - last > 10) { last = now(); fprintf(f, "%3.0f s: grown %u, shrunk %u, refused %u, most %d MB, passes %u, longest poll %.0f ms, wrong words %d, no answer %u\n", now() - t0, grows, shrinks, refused, most, (unsigned)passes, worst * 1000, (int)bad, nohand); }
    }
    stop = 1; for (int i = 0; i < nt; i++) pthread_join(t[i], 0);
    slot(own);
    fprintf(f, "%s: grown %u, shrunk %u (%u again at once), refused %u, passes %u, longest poll %.0f ms (after a change of %d MB, to %d), wrong words %d\n", bad || nohand ? "FAIL" : "PASS", grows, shrinks, twice, refused, (unsigned)passes, worst * 1000, wgrew, wto, (int)bad);
    fclose(f); _swix(Wimp_CloseDown, _INR(0, 1), task, 0x4B534154); return 0;
}
