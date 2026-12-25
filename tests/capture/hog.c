/* hog: a task that touches <MB> of its slot on core 0, then polls, every
   <period> seconds for <secs>, so that the OS has it all to map out at the
   next switch. hog <MB> <period> <secs> <file> [threads]: that many threads on
   MWC's cores read and write 32 MB of their own all the while
   Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <time.h>
#include <pthread.h>
#include <stdatomic.h>
extern int pthread_attr_setmwc_np(pthread_attr_t *, int);
#include <swis.h>
int __dynamic_no_da = 1;
#define MB (1u << 20)
static volatile uint32_t *sb; static atomic_int stop; static atomic_uint passes;
static void *stream(void *a) { unsigned id = (unsigned)(uintptr_t)a; while (!stop) { for (unsigned w = id * (8 * MB / 4); w < (id + 1) * (8 * MB / 4) && !stop; w += 16) sb[w]++; passes++; } return 0; }
static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec / 1e9; }
static int slot(int want) { int cur = -1; _swix(Wimp_SlotSize, _INR(0, 1) | _OUT(0), want, -1, &cur); return cur; }
int main(int argc, char **argv)
{
    int mb = argc > 1 ? atoi(argv[1]) : 32; double per = argc > 2 ? atof(argv[2]) : 3, secs = argc > 3 ? atof(argv[3]) : 30;
    FILE *f = fopen(argc > 4 ? argv[4] : "HogO", "w"); setvbuf(f, 0, _IOLBF, 512);
    static const int msgs[] = { 0 }; int task = 0, reason, block[64];
    if (_swix(Wimp_Initialise, _INR(0, 3) | _OUT(1), 310, 0x4B534154, "SlotHog", msgs, &task)) return 1;
    int own = slot(-1); volatile uint32_t *base = (uint32_t *)(0x8000 + ((own + MB) & ~(MB - 1))); int first = (int)((char *)base - (char *)0x8000);
    int nt = argc > 5 ? atoi(argv[5]) : 0, own32 = nt ? 32 : 0;
    if (slot(first + (mb + own32) * (int)MB) < first + (mb + own32) * (int)MB) { fprintf(f, "no room\n"); return 1; }
    sb = base; base += own32 * (MB / 4); pthread_t t[4]; pthread_attr_t at; pthread_attr_init(&at); pthread_attr_setmwc_np(&at, 1);
    for (int i = 0; i < nt; i++) if (pthread_create(&t[i], &at, stream, (void *)(uintptr_t)i)) fprintf(f, "no thread\n");
    double t0 = now(), next = t0 + 2, worst = 0, sum = 0; int n = 0;
    while (now() - t0 < secs) {
        if (now() >= next) {
            double a = now(); for (unsigned w = 0; w < mb * (MB / 4); w += 16) base[w]++;
            double b = now(), w = 0; for (int k = 0; k < 4; k++) { double c = now(); _swix(Wimp_Poll, _INR(0, 1) | _OUT(0), 0, block, &reason); double d = now() - c; if (d > w) w = d; }
            n++; sum += w; if (w > worst) worst = w; fprintf(f, "%5.1f s: %d MB touched in %.0f ms, mapped out in %.0f ms\n", a - t0, mb, (b - a) * 1000, w * 1000); next = now() + per;
        }
        int tm; _swix(OS_ReadMonotonicTime, _OUT(0), &tm); _swix(Wimp_PollIdle, _INR(0, 2) | _OUT(0), 0, block, tm + 10, &reason);
    }
    stop = 1; for (int i = 0; i < nt; i++) pthread_join(t[i], 0);
    slot(own); fprintf(f, "threads: %.0f MB/s; ", (unsigned)passes * 8 / (now() - t0)); fprintf(f, "%d MB, %d times: map-out %.0f ms average, %.0f longest\nend\n", mb, n, n ? sum * 1000 / n : 0, worst * 1000); fclose(f);
    _swix(Wimp_CloseDown, _INR(0, 1), task, 0x4B534154); return 0;
}
