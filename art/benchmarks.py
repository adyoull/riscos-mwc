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
    ('7-Zip, decompressing', 'MIPS', 1, ('2331', '6103'), ('956', '2322')),
    ('7-Zip, compressing', 'MIPS', 1, ('1998', '4144'), ('742', '1642')),
    ('x264, 720p encoding', 'frames/s', 1, ('10.3', '26.9'), ('3.5', '7.8')),
    ('AV1, 1080p decoding', 'frames/s', 1, ('23.4', '55.4'), ('7.9', '17.7')),
    ('VP9, 1080p decoding', 'frames/s', 1, ('38.5', '83.7'), ('13.4', '26.7')),
    ('Lumen, 8 thumbnails', 's', 0, ('3.58', '1.52'), ('3.86', '1.35')),
    ('Lumen, 8 exports', 's', 0, ('9.28', '6.57'), ('24.02', '14.46'))]
X0, SCALE, BAR = 400, 230, 30; ROW = 2 * BAR + 22
H = 170 + ROW * len(DATA) + 50
im = Image.new('RGB', (W * S, H * S), 'white'); d = ImageDraw.Draw(im)
def text(x, y, t, f, c, a='la'): d.text((x * S, y * S), t, font=f, fill=c, anchor=a)
text(W / 2, 20, 'One core against three worker cores', F(34, '-Bold'), NAVY, 'ma')
text(W / 2, 68, 'How many times as fast with MWC (3.0 is the most three workers can give by themselves)', F(18), SOFT, 'ma')
for x, c, t in ((420, BLUE, 'Raspberry Pi 4'), (680, GREEN, 'ARMX6 (i.MX6 Quad, 948 MHz)')):
    d.rounded_rectangle([x * S, 106 * S, (x + 26) * S, 126 * S], radius=4 * S, fill=c); text(x + 36, 116, t, F(18), NAVY, 'lm')
for k in range(4):
    x = X0 + k * SCALE
    d.line([x * S, 142 * S, x * S, (H - 42) * S], fill=NAVY if k == 0 else GRID, width=2 * S)
    text(x, H - 36, '%dx' % k, F(17), SOFT, 'ma')
def num(v): return '{:,}'.format(int(v)) if '.' not in v else v
y = 152
for name, unit, up, pi, ar in DATA:
    text(X0 - 14, y + BAR, name, F(18), NAVY, 'rm')
    for k, (col, (a, b)) in enumerate(((BLUE, pi), (GREEN, ar))):
        r = float(b) / float(a) if up else float(a) / float(b); n = X0 + r * SCALE; t = y + k * (BAR + 1)
        d.rounded_rectangle([X0 * S, t * S, n * S, (t + BAR - 2) * S], radius=4 * S, fill=col)
        text(n - 10, t + BAR / 2 - 1, '%.1fx' % r, F(17, '-Bold'), 'white', 'rm')
        what = '%s to %s %s' % (num(a), num(b), unit); w = d.textlength(what, font=F(15)) / S
        d.rectangle([(n + 6) * S, t * S, (n + w + 14) * S, (t + BAR - 2) * S], fill='white')   # over the grid
        text(n + 10, t + BAR / 2 - 1, what, F(15), SOFT, 'lm')
    y += ROW
i = PngImagePlugin.PngInfo(); i.add_text('Copyright', 'Copyright (c) 2026 Andrew Youll. MIT licence.')
im.resize((W, H), Image.LANCZOS).save(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'docs', 'images', 'mwc-benchmarks.png'), pnginfo=i)
