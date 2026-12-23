/* iotest: what does file IO cost core 0, and what can the other cores take?
   Reads only. Copyright (c) 2026 Andrew Youll. MIT licence.
   iotest FILE LOG   (a Wimp task: it polls, so the desktop goes on) */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <pthread.h>
#include <unistd.h>
#include <fcntl.h>
#include <time.h>
#include <kernel.h>
extern int pthread_mwc_default_np (int);
extern int pthread_attr_setmwc_np (pthread_attr_t *, int);
#define SEC 2.5
#include <swis.h>
static int osh, raw = 1; static volatile double dead;	/* the readers end by themselves at this time */
static FILE *lg; static int fd; static off_t fsize, pos; static unsigned char *buf; static int wb[64];
static double now (void) { struct timespec t; clock_gettime (CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec / 1e9; }
static void poll (void) { _kernel_swi_regs r; int c = 0;
  do { r.r[0] = 0; r.r[1] = (int) wb; r.r[3] = 0; _kernel_swi (0x400C7, &r, &r);
       if (r.r[0] == 2) { int k = r.r[0]; (void) k; } if (r.r[0] == 17 || r.r[0] == 18) if (wb[4] == 0) exit (0); } while (r.r[0] != 0 && ++c < 50); }
/* a read at a position: OS_GBPB 3 itself, no UnixLib lock (MWC runs it on core 0) */
static int rd (void *b, int s, off_t at) { int left = s; if (!raw) return pread (fd, b, s, at); if (_swix (OS_GBPB, _INR (0, 4) | _OUT (3), 3, osh, b, s, (int) at, &left)) return -1; return s - left; }
static off_t take (int s) { off_t p; if (pos + s > fsize) pos = 0; p = pos; pos += s; return p; }
/* SHA-256: stands for decrypting, unpacking or checking what was read */
static const unsigned K[64]={0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2};
#define R(x,n) ((x)>>(n)|(x)<<(32-(n)))
static unsigned H0[8];
static void sha_h (unsigned *H, const unsigned char *p, int n) { for (; n >= 64; n -= 64, p += 64) { unsigned w[64], a=H[0],b=H[1],c=H[2],d=H[3],e=H[4],f=H[5],g=H[6],h=H[7]; int i;
  for (i=0;i<16;i++) { unsigned v; memcpy(&v,p+4*i,4); w[i]=__builtin_bswap32(v); }
  for (;i<64;i++) w[i]=w[i-16]+w[i-7]+(R(w[i-15],7)^R(w[i-15],18)^w[i-15]>>3)+(R(w[i-2],17)^R(w[i-2],19)^w[i-2]>>10);
  for (i=0;i<64;i++) { unsigned t=h+(R(e,6)^R(e,11)^R(e,25))+((e&f)^(~e&g))+K[i]+w[i], u=(R(a,2)^R(a,13)^R(a,22))+((a&b)^(a&c)^(b&c)); h=g;g=f;f=e;e=d+t;d=c;c=b;b=a;a=t+u; }
  H[0]+=a;H[1]+=b;H[2]+=c;H[3]+=d;H[4]+=e;H[5]+=f;H[6]+=g;H[7]+=h; } }
static void sha (const unsigned char *p, int n) { sha_h (H0, p, n); }
static double gmax, gsum, glast; static int gn, gover;
static void gstart (void) { gmax = gsum = 0; gn = gover = 0; glast = now (); }
static void gap (void) { double t = now (), g = t - glast; glast = t; if (g > gmax) gmax = g; if (g > .02) gover++; gsum += g; gn++; }
static void report (const char *what, int s, double mb, double t, double cmax, double cavg) {
  fprintf (lg, "%-34s %5dK  %6.2f MB/s  step avg %6.2f max %6.1f ms, over 20 ms: %3d of %4d", what, s >> 10, mb / t, gsum / (gn ? gn : 1) * 1e3, gmax * 1e3, gover, gn);
  if (cavg > 0) fprintf (lg, "  a call: avg %7.0f max %7.0f us", cavg * 1e6, cmax * 1e6); fprintf (lg, "\n"); fflush (lg); }
/* one ring of blocks, reader to hasher */
#define NB 8
static volatile int stop; static volatile double done_b; static int S;
static pthread_mutex_t lk = PTHREAD_MUTEX_INITIALIZER; static pthread_cond_t cv = PTHREAD_COND_INITIALIZER; static int head, tail;
static void *w_read (void *a) { while (!stop && now () < dead) { if (rd (buf, S, take (S)) != S) break; if (a) sha (buf, S); done_b += S; } return 0; }
static void *w_hash (void *a) { for (;;) { int i; pthread_mutex_lock (&lk); while (head == tail && !stop) pthread_cond_wait (&cv, &lk); if (head == tail) { pthread_mutex_unlock (&lk); return 0; } i = tail; pthread_mutex_unlock (&lk);
    sha (buf + (i % NB) * S, S); done_b += S; pthread_mutex_lock (&lk); tail++; pthread_cond_broadcast (&cv); pthread_mutex_unlock (&lk); } }
static void *w_fill (void *a) { while (!stop && now () < dead) { int i; pthread_mutex_lock (&lk); while (head - tail >= NB && !stop) pthread_cond_wait (&cv, &lk); i = head; pthread_mutex_unlock (&lk); if (stop) break;
    if (rd (buf + (i % NB) * S, S, take (S)) != S) break; pthread_mutex_lock (&lk); head++; pthread_cond_broadcast (&cv); pthread_mutex_unlock (&lk); } return 0; }
static void run (const char *name, int s, void *(*f1) (void *), void *a1, void *(*f2) (void *)) { pthread_t t1, t2; double t0, t; pthread_attr_t at;
  S = s; stop = 0; dead = now () + SEC + 1; done_b = 0; head = tail = 0; pthread_attr_init (&at); pthread_attr_setmwc_np (&at, 1);
  pthread_create (&t1, &at, f1, a1); if (f2) pthread_create (&t2, &at, f2, 0);
  t0 = now (); gstart (); while ((t = now () - t0) < SEC) { poll (); gap (); }
  { double b = done_b; pthread_mutex_lock (&lk); stop = 1; pthread_cond_broadcast (&cv); pthread_mutex_unlock (&lk); pthread_join (t1, 0); if (f2) pthread_join (t2, 0); report (name, s, b / 1048576, t, 0, 0); } }
/* several hashers: st 0 free, 1 full, 2 being hashed */
static volatile int st[NB]; static volatile int hashed[4];
static void *m_hash (void *a) { unsigned h[8] = { 0 }; int me = (int) a; for (;;) { int i; pthread_mutex_lock (&lk); while (st[tail % NB] != 1 && !stop) pthread_cond_wait (&cv, &lk); if (stop) { pthread_mutex_unlock (&lk); return 0; } i = tail++ % NB; st[i] = 2; pthread_mutex_unlock (&lk);
    sha_h (h, buf + i * S, S); pthread_mutex_lock (&lk); st[i] = 0; done_b += S; hashed[me]++; pthread_cond_broadcast (&cv); pthread_mutex_unlock (&lk); } }
static void *m_fill (void *a) { while (!stop && now () < dead) { int i; pthread_mutex_lock (&lk); while (st[head % NB] != 0 && !stop) pthread_cond_wait (&cv, &lk); i = head % NB; pthread_mutex_unlock (&lk); if (stop) break;
    if (rd (buf + i * S, S, take (S)) != S) break; pthread_mutex_lock (&lk); st[i] = 1; head++; pthread_cond_broadcast (&cv); pthread_mutex_unlock (&lk); } return 0; }
static void multi (int s, int nh, int wread) { pthread_t t[4], f; pthread_attr_t at; double t0, tm, b; int i; char name[64];
  S = s; stop = 0; done_b = 0; head = tail = 0; for (i = 0; i < NB; i++) st[i] = 0; dead = now () + SEC + 1; pthread_attr_init (&at); pthread_attr_setmwc_np (&at, 1);
  for (i = 0; i < nh; i++) { hashed[i] = 0; pthread_create (&t[i], &at, m_hash, (void *) i); } if (wread) pthread_create (&f, &at, m_fill, 0);
  t0 = now (); gstart (); while ((tm = now () - t0) < SEC) { if (!wread) { int k; pthread_mutex_lock (&lk); k = st[head % NB] == 0; pthread_mutex_unlock (&lk);
      if (k) { rd (buf + head % NB * s, s, take (s)); pthread_mutex_lock (&lk); st[head % NB] = 1; head++; pthread_cond_broadcast (&cv); pthread_mutex_unlock (&lk); } } poll (); gap (); }
  b = done_b; pthread_mutex_lock (&lk); stop = 1; pthread_cond_broadcast (&cv); pthread_mutex_unlock (&lk); for (i = 0; i < nh; i++) pthread_join (t[i], 0); if (wread) pthread_join (f, 0);
  sprintf (name, "%s reads, %d hash", wread ? "a worker" : "core 0", nh); report (name, s, b / 1048576, tm, 0, 0); }
int main (int c, char **v) {
  static const int sz[] = { 4, 16, 64, 256, 1024 }; int i, cores; double t0, t, cm, cs; int n; _kernel_swi_regs r; static int msg[1] = { 0 };
  if (c < 3) return 1; lg = fopen (v[2], "w"); fd = open (v[1], O_RDONLY); if (!lg || fd < 0) { if (lg) fprintf (lg, "can't open %s\n", v[1]); return 1; }
  if (_swix (OS_Find, _INR (0, 1) | _OUT (0), 0x4F, v[1], &osh)) return 1; if (!osh) return 1; fsize = lseek (fd, 0, SEEK_END); buf = malloc (NB * 1048576 + 64); memset (buf, 1, NB * 1048576);
  pthread_mwc_default_np (1); cores = sysconf (_SC_NPROCESSORS_ONLN) - 1; pthread_mwc_default_np (0);
  r.r[0] = 310; r.r[1] = 0x4B534154; r.r[2] = (int) "IOTest"; r.r[3] = (int) msg; if (_kernel_swi (0x400C0, &r, &r)) return 1;
  fprintf (lg, "%s, %d MB; %d worker cores\n", v[1], (int) (fsize >> 20), cores);
  { double x;  t0 = now (); for (i = 0; i < 64; i++) sha (buf, 65536); x = now () - t0; fprintf (lg, "SHA-256 on core 0: %.1f MB/s\n", 4 / x); }
  { int s = 65536; double mb = 0; t0 = now (); gstart (); while ((t = now () - t0) < SEC) { pread (fd, buf, s, take (s)); sha (buf, s); mb += s / 1048576.; poll (); gap (); } report ("read+hash: both on core 0", s, mb, t, 0, 0); }
  if (cores > 0) { int k, z; for (z = 65536; z <= 262144; z *= 4) { for (k = 1; k <= cores; k++) multi (z, k, 0); for (k = 1; k < cores; k++) multi (z, k, 1); } }
  _swix (OS_Find, _INR (0, 1), 0, osh);
  fprintf (lg, "END\n"); fclose (lg); r.r[0] = 0; r.r[1] = 0x4B534154; return 0; }
