#!/usr/bin/env python3
# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
# MWC's speed from version to version, from results/progress (one folder a run: p* a Pi 4, a* an ARMX6).
#   python3 art/progress.py -> docs/images/mwc-progress.png, and the medians as a table (-v: every run)
import glob, math, os, re, statistics, sys
from PIL import Image, ImageDraw, ImageFont, PngImagePlugin
TOP = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'); VERS = (118, 119, 120, 121, 124)
def read(run, v):
    r = {}; p = ''
    def t(k):
        f = os.path.join(TOP, 'results/progress', run, '%s%d.txt' % (k, v))
        return open(f, encoding='latin-1').read() if os.path.exists(f) else ''
    L = t('O').splitlines()
    if L: assert L[0] == 'MWC 1.%d' % (v % 100), (run, v, L[0])
    for l in L[1:]:
        m = re.match(r'(\s*)(.+?)\s{2,}([\d.]+)', l)
        if not m: continue
        n = m[2]
        if m[1]: n = p + ' / ' + n
        else: p = n.split(':')[0]
        r[n] = float(m[3])
    for n, k, x in (('sysbench cpu', 'A', r'events per second:\s+([\d.]+)'), ('sysbench threads', 'B', r'total number of events:\s+(\d+)'),
                    ('sysbench memory', 'C', r'transferred \(([\d.]+)'), ('7-Zip compress', 'Z', r'Avr:.*?(\d+)\s+\|'), ('7-Zip decompress', 'Z', r'Avr:.*\s(\d+)\s*$')):
        m = re.search(x, t(k), re.M)
        if m: r[n] = float(m[1]) / (5 if k == 'B' else 1)
    return r
D = {}
for run in sorted(os.listdir(os.path.join(TOP, 'results/progress'))):
    if not os.path.isdir(os.path.join(TOP, 'results/progress', run)): continue
    for v in VERS:
        for n, x in read(run, v).items(): D.setdefault(n, {}).setdefault((run[0], v), []).append(x)
def med(n, mc, v): x = D.get(n, {}).get((mc, v)); return statistics.median(x) if x else None
def num(x): return '-' if x is None else '0' if x == 0 else '{:,.0f}'.format(x) if x >= 100 else '%.3g' % x
for mc, t in (('p', 'Pi 4'), ('a', 'ARMX6')):
    print('\n%-58s' % t + ''.join('%22s' % ('1.%d' % (v % 100)) for v in VERS))
    for n in D:
        print('%-58s' % n + ''.join('%22s' % (' '.join(num(x) for x in D[n].get((mc, v), [])) if '-v' in sys.argv else num(med(n, mc, v))) for v in VERS))

S = 2; W = 1400; BLUE = (30, 110, 215); GREEN = (40, 140, 80); NAVY = (10, 18, 48); SOFT = (70, 80, 110); GRID = (215, 220, 230)
F = lambda n, b='': ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans%s.ttf' % b, n * S)
# (measure, title, what it is, log scale)
P = [('suspend a running thread: mean', 'Suspend a running thread', 'µs, shorter is better', 1),
     ('kill one thread, another busy: mean', 'Kill one thread while another is busy', 'µs, shorter is better', 1),
     ('code sync, whole form, worker', 'Whole code sync on a worker', 'µs, shorter is better', 1),
     ('make and end a thread', 'Make and end a thread', 'µs, shorter is better', 0),
     ('sysbench cpu', 'sysbench cpu, 4 threads', 'events a second, longer is better', 0),
     ('7-Zip decompress', '7-Zip, decompressing, 4 threads', 'MIPS, longer is better', 0)]
PW, PH, BAR = 640, 330, 23; H = 150 + PH * 3 + 40
im = Image.new('RGB', (W * S, H * S), 'white'); d = ImageDraw.Draw(im)
def text(x, y, t, f, c, a='la'): d.text((x * S, y * S), t, font=f, fill=c, anchor=a)
text(W / 2, 20, 'MWC from version to version', F(34, '-Bold'), NAVY, 'ma')
x = 480
for c, t in ((BLUE, 'Pi 4'), (GREEN, 'ARMX6')):
    d.rounded_rectangle([x * S, 84 * S, (x + 26) * S, 104 * S], radius=4 * S, fill=c); text(x + 35, 94, t, F(18), NAVY, 'lm'); x += 220
for i, (n, title, unit, log) in enumerate(P):
    x0 = 40 + (i % 2) * (PW + 40); y0 = 140 + i // 2 * PH; bx = x0 + 60; room = PW - 60 - 100
    text(x0, y0, title, F(20, '-Bold'), NAVY); text(x0, y0 + 27, unit + (', log scale from 0.5' if log else ''), F(15), SOFT)
    top = max(med(n, m, v) or 0 for m in 'pa' for v in VERS)
    size = (lambda q: math.log10(q / .5) / math.log10(top / .5) * room) if log else (lambda q: q / top * room)
    y = y0 + 56; d.line([bx * S, y * S, bx * S, (y + 5 * (2 * BAR + 4) - 2) * S], fill=NAVY, width=S)
    for v in VERS:
        text(bx - 10, y + BAR, '1.%d' % (v % 100), F(17, '-Bold' if v == 124 else ''), NAVY, 'rm')
        for k, m in enumerate('pa'):
            q = med(n, m, v); t = y + k * BAR
            if q is None: continue
            e = bx + max(4, size(q)); d.rounded_rectangle([bx * S, t * S, e * S, (t + BAR - 3) * S], radius=4 * S, corners=(False, True, True, False), fill=(BLUE, GREEN)[k])
            text(e + 8, t + BAR / 2 - 1, num(q), F(15), NAVY, 'lm')
        y += 2 * BAR + 4
i = PngImagePlugin.PngInfo(); i.add_text('Copyright', 'Copyright (c) 2026 Andrew Youll. MIT licence.')
im.resize((W, H), Image.LANCZOS).save(os.path.join(TOP, 'docs/images/mwc-progress.png'), pnginfo=i)
