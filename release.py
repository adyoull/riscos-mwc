#!/usr/bin/env python3
# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
# Makes the release zips, with RISC OS file types: python3 release.py OUTDIR
# MWCJobs on its own, when MWC itself hasn't changed: python3 release.py OUTDIR jobs
import hashlib, os, struct, sys, time, zipfile
TOP = os.path.dirname(os.path.abspath(__file__)); OUT = sys.argv[1]; NAME = '1.35-beta'; JOBS = '1.35.1-beta'
ONLY_JOBS = sys.argv[2:] == ['jobs']
if len(sys.argv) > 2 and not ONLY_JOBS: sys.exit('python3 release.py OUTDIR [jobs]')
STAMP = time.localtime()[:6]; CS = int((time.time() + 2208988800) * 100)
TYPES = {'.md': 'fff', '.png': 'b60'}

def add(z, src, name):
    """name is a RISC OS leaf path with / between directories; ,xxx in src gives the type"""
    base, ext = os.path.splitext(src); ty = 'fff'
    if len(src) > 4 and src[-4] == ',': ty = src[-3:]
    elif ext in TYPES: ty = TYPES[ext]
    if len(name) > 4 and name[-4] == ',': name = name[:-4]
    i = zipfile.ZipInfo(name, STAMP); i.compress_type = zipfile.ZIP_DEFLATED; i.external_attr = 0o644 << 16
    i.extra = struct.pack('<HH4sIII4x', 0x4341, 20, b'ARC0', 0xFFF00000 | int(ty, 16) << 8 | (CS >> 32) & 255, CS & 0xFFFFFFFF, 3)
    z.writestr(i, open(os.path.join(TOP, src), 'rb').read())

def tree(z, src, name):
    for d, sub, fs in os.walk(os.path.join(TOP, src)):
        sub.sort()
        for f in sorted(fs):
            p = os.path.relpath(os.path.join(d, f), TOP)
            add(z, p, name + '/' + os.path.relpath(p, src))

def check_diagrams():
    """Every diagram is on the README's front page, is what art/diagram.py makes now, and shows this version."""
    import subprocess, tempfile
    from PIL import Image, ImageChops
    readme = open(os.path.join(TOP, 'README.md'), encoding='utf-8').read(); bad = []
    source = open(os.path.join(TOP, 'art/diagram.py'), encoding='utf-8').read()
    if 'How MWC works (%s)' % NAME.split('-')[0] not in source: bad.append('art/diagram.py: "How MWC works" is not for ' + NAME)
    with tempfile.TemporaryDirectory() as t:
        new = os.path.join(t, 'docs', 'images'); os.makedirs(new); os.makedirs(os.path.join(t, 'jobs', 'MWCJobs', 'images'))
        subprocess.run([sys.executable, os.path.join(TOP, 'art/diagram.py')], check=True, stdout=subprocess.DEVNULL, env=dict(os.environ, MWC_ART_OUT=new))
        made = [os.path.relpath(os.path.join(d, f), t) for d, _, fs in os.walk(t) for f in fs]
        for f in made:
            a, b = Image.open(os.path.join(t, f)).convert('RGB'), Image.open(os.path.join(TOP, f)).convert('RGB')
            if a.size != b.size or ImageChops.difference(a, b).getbbox(): bad.append(f + ': out of date, run art/diagram.py and art/stamp.py')
    for f in made + ['docs/images/mwc-benchmarks.png', 'docs/images/mwc-progress.png']:
        if '](%s)' % f not in readme: bad.append(f + ': not in README.md')
    if bad: sys.exit('release.py stopped:\n  ' + '\n  '.join(bad))

def check_modules():
    """Each module's version, its MWC$Level and its MD5 agree with INTERFACE.md and the release notes."""
    import re
    level = re.match(r'# MWC interface, level (\d+)', open(os.path.join(TOP, 'INTERFACE.md'), encoding='utf-8').read()).group(1)
    notes = open(os.path.join(TOP, 'RELEASE-NOTES-%s.md' % NAME), encoding='utf-8').read(); bad = []
    for m, f in (('Pi4', 'dist/MWC,ffa'), ('iMX6', 'dist/MWC-A9,ffa'), ('Linux', 'rol/MWC,ffa')):
        d = open(os.path.join(TOP, 'cores/Resources/!Cores/Modules/%s,ffa' % m), 'rb').read()
        if d != open(os.path.join(TOP, f), 'rb').read(): bad.append('Resources.!Cores.Modules.%s is not %s' % (m, f))
        if b'MWC\t\t%s (' % NAME.split('-')[0].encode() not in d: bad.append(m + ': the help text has another version')
        if m != 'Linux' and b'MWC$Level\0%s\0' % level.encode() not in d: bad.append(m + ': MWC$Level is not ' + level)
        if hashlib.md5(d).hexdigest() not in notes: bad.append(m + ': its MD5 is not in the release notes')
    if '#define MWC_LEVEL\t%s\n' % level not in open(os.path.join(TOP, 'rol/src/mwcl.h')).read(): bad.append('rol/src/mwcl.h: MWC_LEVEL is not ' + level)
    if '!Boot.Resources' not in notes: bad.append("the release notes don't say that Resources.!Cores goes in !Boot.Resources")
    if bad: sys.exit('release.py stopped:\n  ' + '\n  '.join(bad))

check_diagrams()
check_modules()
os.makedirs(OUT, exist_ok=True)
a = os.path.join(OUT, 'MWC-%s.zip' % NAME); b = os.path.join(OUT, 'MWCJobs-%s.zip' % (JOBS if ONLY_JOBS else NAME))
# (so a published version's zips can't be made again with other files in them)
if 'Version %s,' % (JOBS if ONLY_JOBS else NAME).replace('-', ' ') not in open(os.path.join(TOP, 'jobs/MWCJobs/ReadMe.md'), encoding='utf-8').read(): sys.exit("MWCJobs' ReadMe.md has another version")
if not ONLY_JOBS:
  with zipfile.ZipFile(a, 'w') as z:
    add(z, 'RELEASE-NOTES-%s.md' % NAME, 'MWC/ReadMe.md'); add(z, 'LICENSE', 'MWC/LICENSE')
    tree(z, 'cores/Resources/!Cores', 'MWC/Resources/!Cores'); tree(z, 'cores/Utilities/!Cores', 'MWC/Utilities/!Cores')
    add(z, 'cores/PreDesk-MWC,feb', 'MWC/PreDesk-MWC')
    tree(z, 'jobs/MWCJobs', 'MWC/MWCJobs')
    for f in ('README.md', 'INTERFACE.md', 'CHANGELOG.md', 'LICENSE'): add(z, f, 'MWC/Docs/' + f)
    for f in sorted(os.listdir(TOP)):
        if f.startswith('RELEASE-NOTES-') and f.endswith('.md'): add(z, f, 'MWC/Docs/' + f)
    add(z, 'rol/src/README.md', 'MWC/Docs/rol/src/README.md')
    add(z, 'src/README.md', 'MWC/Docs/src/README.md')
    tree(z, 'docs', 'MWC/Docs/docs'); tree(z, 'jobs/MWCJobs/images', 'MWC/Docs/jobs/MWCJobs/images')
    add(z, 'jobs/MWCJobs/Guide.md', 'MWC/Docs/jobs/MWCJobs/Guide.md'); add(z, 'jobs/MWCJobs/ReadMe.md', 'MWC/Docs/jobs/MWCJobs/ReadMe.md')
with zipfile.ZipFile(b, 'w') as z: tree(z, 'jobs/MWCJobs', 'MWCJobs')
with open(os.path.join(OUT, 'SHA256SUMS'), 'w') as f:
    for p in ((b,) if ONLY_JOBS else (a, b)): f.write('%s  %s\n' % (hashlib.sha256(open(p, 'rb').read()).hexdigest(), os.path.basename(p)))
