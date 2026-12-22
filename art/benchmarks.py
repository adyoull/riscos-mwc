#!/usr/bin/env python3
# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
# The README's benchmark chart: python3 art/benchmarks.py -> docs/images/mwc-benchmarks.png
import os
from PIL import Image, ImageDraw, ImageFont, PngImagePlugin
S = 2; W, ROW, X0, SCALE = 1400, 44, 560, 215
D = '/usr/share/fonts/truetype/dejavu/DejaVuSans%s.ttf'
def F(n, b=''): return ImageFont.truetype(D % b, n * S)
NAVY = (10, 18, 48); BLUE = (30, 110, 215); GREEN = (40, 140, 80); SOFT = (70, 80, 110); GRID = (215, 220, 230)
DATA = [
    ('Raspberry Pi 4', BLUE, [
        ('Mandelbrot in BASIC (MWCJobs)', 1.02, 0.34, '1.02 to 0.34 s', 0),
        ('sysbench cpu', 130.5, 392.3, '130 to 392 events/s', 1),
        ('7-Zip, decompressing', 2331, 6103, '2,331 to 6,103 MIPS', 1),
        ('ffmpeg, AV1 1080p', 23.0, 56.0, '23 to 56 frames/s', 1),
        ('Lumen, 8 thumbnails', 3.58, 1.52, '3.58 to 1.52 s', 0),
        ('7-Zip, compressing', 1998, 4144, '1,998 to 4,144 MIPS', 1),
        ('Lumen, 8 exports', 9.28, 6.57, '9.28 to 6.57 s', 0)]),
    ('ARMX6 (i.MX6 Quad at 948 MHz)', GREEN, [
        ('Mandelbrot in BASIC (MWCJobs)', 3.69, 1.23, '3.69 to 1.23 s', 0),
        ('Mandelbrot in DDE C (MWCJobs)', 5.65, 1.88, '5.65 to 1.88 s', 0),
        ('Mandelbrot in VFP (MWCJobs)', 2.57, 0.90, '2.57 to 0.90 s', 0)])]
H = 150 + sum(56 + ROW * len(r) for _, _, r in DATA) + 60
im = Image.new('RGB', (W * S, H * S), 'white'); d = ImageDraw.Draw(im)
def text(x, y, t, f, c, a='la'): d.text((x * S, y * S), t, font=f, fill=c, anchor=a)
text(W / 2, 20, 'One core against three worker cores', F(34, '-Bold'), NAVY, 'ma')
text(W / 2, 68, 'How many times as fast with MWC (3.0 is the most three workers can give by themselves)', F(18), SOFT, 'ma')
top, y = 112, 112
for k in range(4):
    x = X0 + k * SCALE
    d.line([x * S, top * S, x * S, (H - 50) * S], fill=NAVY if k == 0 else GRID, width=2 * S)
    text(x, H - 42, '%dx' % k, F(17), SOFT, 'ma')
for name, col, rows in DATA:
    text(30, y + 10, name, F(22, '-Bold'), col); y += 50
    for t, a, b, what, up in rows:
        r = b / a if up else a / b; n = X0 + r * SCALE
        text(X0 - 14, y + ROW / 2, t, F(18), NAVY, 'rm')
        d.rounded_rectangle([X0 * S, (y + 7) * S, n * S, (y + ROW - 7) * S], radius=5 * S, fill=col)
        text(n - 12, y + ROW / 2, '%.1fx' % r, F(18, '-Bold'), 'white', 'rm')
        x = max(n, X0 + 180) + 12; w = d.textlength(what, font=F(16)) / S
        d.rectangle([(x - 4) * S, (y + 8) * S, (x + w + 4) * S, (y + ROW - 8) * S], fill='white')  # over the grid
        text(x, y + ROW / 2, what, F(16), SOFT, 'lm'); y += ROW
    y += 6
i = PngImagePlugin.PngInfo(); i.add_text('Copyright', 'Copyright (c) 2026 Andrew Youll. MIT licence.')
im.resize((W, H), Image.LANCZOS).save(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'docs', 'images', 'mwc-benchmarks.png'), pnginfo=i)
