/* Who had core 0: MWC_ReadCore0 before and after, by task name.
   Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
#define C0MAX 80
typedef struct { uint32_t w[8]; struct { uint32_t h, lo, hi, polls; } e[C0MAX]; } core0_t;
static void c0_read(core0_t *c) { memset(c, 0, sizeof *c); int n = 0; _swix(0x5B140 + 19, _INR(0, 1) | _OUT(0), c, sizeof *c, &n); }
static double c0_rate(void) { static double r; if (!r) { unsigned v = 0; if (_swix(0x5B140 + 14, _OUT(2), &v) || !v) v = 1; r = v; } return r; }
static const char *c0_name(uint32_t h)
{
    static char nm[24]; static struct { uint32_t h; const char *n; uint32_t slot, fl; } b[16]; int r0 = 0;
    for (int g = 0; g < 20 && r0 >= 0; g++) {
        char *end = 0; if (_swix(0x42681, _INR(0, 2) | _OUTR(0, 1), r0, b, sizeof b, &r0, &end)) break;
        for (int i = 0; (char *)&b[i] < end; i++) if ((b[i].h & 0xffff) == (h & 0xffff)) { int k = 0; while (k < 23 && (unsigned char)b[i].n[k] >= 32) nm[k] = b[i].n[k], k++; nm[k] = 0; return nm; }
    }
    snprintf(nm, sizeof nm, "&%08x", (unsigned)h); return nm;
}
static void c0_diff(FILE *f, const core0_t *a, const core0_t *b)
{
    double hz = c0_rate();
    fprintf(f, "   idle/Wimp %.0f ms;", (double)(((uint64_t)b->w[5] << 32 | b->w[4]) - ((uint64_t)a->w[5] << 32 | a->w[4])) * 1000 / hz);
    for (unsigned i = 0; i < b->w[0] && i < C0MAX; i++) {
        uint64_t t = (uint64_t)b->e[i].hi << 32 | b->e[i].lo; unsigned p = b->e[i].polls;
        for (unsigned j = 0; j < a->w[0] && j < C0MAX; j++) if (a->e[j].h == b->e[i].h) { t -= (uint64_t)a->e[j].hi << 32 | a->e[j].lo; p -= a->e[j].polls; }
        if (p || t) fprintf(f, " %s %.1f ms, %u polls;", c0_name(b->e[i].h), t * 1000.0 / hz, p);
    }
    fprintf(f, "\n");
}
