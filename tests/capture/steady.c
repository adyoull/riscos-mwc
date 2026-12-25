/* steady: a slot of <MB>, 3 threads filling it, then the task polls and
   touches 512 pages a turn, 10 times 3 s; times the polls and the touching
   apart, and says who had core 0. steady <MB> <file>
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
extern int pthread_attr_setmwc_np(pthread_attr_t *, int);
#define MB (1u << 20)
static core0_t ca, cb; static uint32_t *base; static atomic_int n, stop;
static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec / 1e9; }
static void *work(void *a)
{
    int id = (int)(intptr_t)a;
    while (!stop) { int m = n; for (int i = id; i < m && !stop; i += 3) for (unsigned w = 0; w < MB / 4; w += 16) base[i * (MB / 4) + w]++; if (m <= id) { struct timespec t = { 0, 2000000 }; nanosleep(&t, 0); } }
    return 0;
}
static int slot(int want) { int cur = -1; _swix(Wimp_SlotSize, _INR(0, 1) | _OUT(0), want, -1, &cur); return cur; }
int main(int argc, char **argv)
{
    int want = argc > 1 ? atoi(argv[1]) : 64; FILE *f = fopen(argc > 2 ? argv[2] : "SteadyO", "w"); setvbuf(f, 0, _IOLBF, 512);
    static const int msgs[] = { 0 }; int task = 0, reason, block[64]; unsigned sum = 0;
    if (_swix(Wimp_Initialise, _INR(0, 3) | _OUT(1), 310, 0x4B534154, "SlotSteady", msgs, &task)) return 1;
    int own = slot(-1); base = (uint32_t *)(0x8000 + ((own + MB) & ~(MB - 1))); int first = (int)((char *)base - (char *)0x8000);
    pthread_t t[3]; pthread_attr_t at; pthread_attr_init(&at); pthread_attr_setmwc_np(&at, 1);
    for (int i = 0; i < 3; i++) if (pthread_create(&t[i], &at, work, (void *)(intptr_t)i)) fprintf(f, "no thread\n");
    for (int m = 4; m <= want; m += 4) { if (slot(first + m * (int)MB) < first + m * (int)MB) { fprintf(f, "refused at %d\n", m); break; } memset((char *)base + (m - 4) * MB, 0, 4 * MB); n = m; for (int k = 0; k < 3; k++) _swix(Wimp_Poll, _INR(0, 1) | _OUT(0), 0, block, &reason); }
    for (int r = 0; r < 10; r++) {
        double a = now(), pt = 0, tt = 0; unsigned polls = 0, slow = 0; c0_read(&ca);
        while (now() - a < 3) {
            double c = now(); _swix(Wimp_Poll, _INR(0, 1) | _OUT(0), 0, block, &reason); double d = now(); pt += d - c; polls++;
            for (int k = 0; k < 512; k++) sum += base[((k >> 6) % (n / 4)) * MB + ((k & 63) * 1024 + polls * 16 + 8) % MB];
            double e = now() - d; tt += e; if (e > 0.001) slow++;
        }
        c0_read(&cb);
        fprintf(f, "%2d: %5.0f polls/s; a poll %.0f us, touching %.0f us (over 1 ms %u of %u times)\n", r, polls / (now() - a), pt * 1e6 / polls, tt * 1e6 / polls, slow, polls); c0_diff(f, &ca, &cb);
    }
    stop = 1; for (int i = 0; i < 3; i++) pthread_join(t[i], 0);
    slot(own); fprintf(f, "end %u\n", sum & 1); fclose(f); _swix(Wimp_CloseDown, _INR(0, 1), task, 0x4B534154); return 0;
}
