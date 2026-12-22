#!/usr/bin/env python3
# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
# The README's benchmark chart: python3 art/benchmarks.py -> docs/images/mwc-benchmarks.png
import os
from PIL import Image, ImageDraw, ImageFont, PngImagePlugin
S = 2; W = 1400
D = '/usr/share/fonts/truetype/dejavu/DejaVuSans%s.ttf'
def F(n, b=''): return ImageFont.truetype(D % b, n * S)
NAVY = (10, 18, 48); BLUE = (30, 110, 215); GREEN = (40, 140, 80); SOFT = (70, 80, 110); GRID = (215, 220, 230)
# test, unit, more is better, (Pi 4: one core, with MWC), (ARMX6: one core, with MWC)
DATA = [
    ('Mandelbrot in BASIC (MWCJobs)', 's', 0, ('1.02', '0.34'), ('3.69', '1.23')),
    ('Mandelbrot in DDE C (MWCJobs)', 's', 0, ('2.57', '0.86'), ('5.65', '1.88')),
    ('sysbench cpu', 'events/s', 1, ('130.5', '392.3'), ('58.9', '165.3')),
    ('7-Zip, decompressing', 'MIPS', 1, ('2331', '6103'), ('939', '2322')),
    ('7-Zip, compressing', 'MIPS', 1, ('1998', '4144'), ('738', '1642')),
    ('x264, 720p encoding', 'frames/s', 1, ('10.3', '26.9'), ('3.5', '7.8')),
    ('AV1, 1080p decoding', 'frames/s', 1, ('23.4', '55.4'), ('7.9', '17.7')),
    ('VP9, 1080p decoding', 'frames/s', 1, ('38.5', '83.7'), ('13.4', '26.7')),
    ('Lumen, 8 thumbnails', 's', 0, ('3.58', '1.52'), ('3.86', '1.35')),
    ('Lumen, 8 exports', 's', 0, ('9.28', '6.57'), ('24.02', '14.46'))]
X0, SCALE, BAR = 390, 252, 24; ROW = 4 * BAR + 26
LBLUE = (160, 198, 242); LGREEN = (165, 212, 180)
BARS = ((LBLUE, 'Pi 4, one core'), (BLUE, 'Pi 4 with MWC'), (LGREEN, 'ARMX6, one core'), (GREEN, 'ARMX6 with MWC'))
H = 166 + ROW * len(DATA) + 46
im = Image.new('RGB', (W * S, H * S), 'white'); d = ImageDraw.Draw(im)
def text(x, y, t, f, c, a='la'): d.text((x * S, y * S), t, font=f, fill=c, anchor=a)
text(W / 2, 20, 'With and without MWC', F(34, '-Bold'), NAVY, 'ma')
text(W / 2, 68, 'Speed, taking the Pi 4 on one core as 1. Longer is faster.', F(18), SOFT, 'ma')
x = 250
for c, t in BARS:
    d.rounded_rectangle([x * S, 104 * S, (x + 26) * S, 124 * S], radius=4 * S, fill=c); text(x + 35, 114, t, F(18), NAVY, 'lm')
    x += 35 + d.textlength(t, font=F(18)) / S + 36
for k in range(4):
    x = X0 + k * SCALE
    d.line([x * S, 140 * S, x * S, (H - 42) * S], fill=NAVY if k == 0 else GRID, width=2 * S)
    text(x, H - 36, str(k), F(17), SOFT, 'ma')
def num(v): return '{:,}'.format(int(v)) if '.' not in v else v
y = 150
for name, unit, up, pi, ar in DATA:
    text(X0 - 14, y + 2 * BAR, name, F(18), NAVY, 'rm'); base = float(pi[0])
    for k, v in enumerate(pi + ar):
        r = float(v) / base if up else base / float(v); n = X0 + r * SCALE; t = y + k * BAR
        d.rounded_rectangle([X0 * S, t * S, n * S, (t + BAR - 3) * S], radius=4 * S, fill=BARS[k][0])
        what = '%s %s' % (num(v), unit)
        if k & 1:
            a, b = (pi, ar)[k // 2]; g = float(b) / float(a) if up else float(a) / float(b); what += ' (%.1fx)' % g
        f = F(15, '-Bold' if k & 1 else ''); w = d.textlength(what, font=f) / S
        d.rectangle([(n + 5) * S, t * S, (n + w + 13) * S, (t + BAR - 3) * S], fill='white')    # over the grid
        text(n + 9, t + BAR / 2 - 1, what, f, NAVY if k & 1 else SOFT, 'lm')
    y += ROW
i = PngImagePlugin.PngInfo(); i.add_text('Copyright', 'Copyright (c) 2026 Andrew Youll. MIT licence.')
im.resize((W, H), Image.LANCZOS).save(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'docs', 'images', 'mwc-benchmarks.png'), pnginfo=i)
