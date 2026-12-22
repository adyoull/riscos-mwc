#!/usr/bin/env python3
# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
# Makes the release zips, with RISC OS file types: python3 release.py OUTDIR
import hashlib, os, struct, sys, time, zipfile
TOP = os.path.dirname(os.path.abspath(__file__)); OUT = sys.argv[1]; NAME = '1.18-beta'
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

os.makedirs(OUT, exist_ok=True)
a = os.path.join(OUT, 'MWC-%s.zip' % NAME); b = os.path.join(OUT, 'MWCJobs-%s.zip' % NAME)
with zipfile.ZipFile(a, 'w') as z:
    add(z, 'RELEASE-NOTES-%s.md' % NAME, 'MWC/ReadMe.md'); add(z, 'LICENSE', 'MWC/LICENSE')
    tree(z, 'cores/!Cores', 'MWC/!Cores'); add(z, 'cores/PreDesk-MWC,feb', 'MWC/PreDesk-MWC')
    tree(z, 'jobs/MWCJobs', 'MWC/MWCJobs')
    for f in ('README.md', 'INTERFACE.md', 'CHANGELOG.md', 'LICENSE'): add(z, f, 'MWC/Docs/' + f)
    tree(z, 'docs', 'MWC/Docs/docs'); tree(z, 'jobs/MWCJobs/images', 'MWC/Docs/jobs/MWCJobs/images')
    add(z, 'jobs/MWCJobs/Guide.md', 'MWC/Docs/jobs/MWCJobs/Guide.md'); add(z, 'jobs/MWCJobs/ReadMe.md', 'MWC/Docs/jobs/MWCJobs/ReadMe.md')
with zipfile.ZipFile(b, 'w') as z: tree(z, 'jobs/MWCJobs', 'MWCJobs')
with open(os.path.join(OUT, 'SHA256SUMS'), 'w') as f:
    for p in (a, b): f.write('%s  %s\n' % (hashlib.sha256(open(p, 'rb').read()).hexdigest(), os.path.basename(p)))
