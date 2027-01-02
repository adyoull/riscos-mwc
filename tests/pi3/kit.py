# Copyright (c) 2026-2027 Andrew Youll. MIT licence (see LICENSE).
# The kit for a real Pi 3: python3 tests/pi3/kit.py OUT.zip SWIT, where SWIT is tests/kernelswi built.
# First: sh build.sh, and mwc.s with --defsym PI3TEST=1 as build/MWC-Pi3,ffa (git checkout dist after).
import sys, os, zipfile, struct, datetime
TOP = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))); CS = None
d = datetime.datetime.now(); STAMP = d.timetuple()[:6]; CS = int((d - datetime.datetime(1900, 1, 1)).total_seconds() * 100)
z = zipfile.ZipFile(sys.argv[1], 'w')
def add(src, name, ty=None):
    if ty is None: ty = src[-3:] if src[-4:-3] == ',' else 'fff'
    i = zipfile.ZipInfo(name, STAMP); i.compress_type = zipfile.ZIP_DEFLATED; i.external_attr = 0o644 << 16
    i.extra = struct.pack('<HH4sIII4x', 0x4341, 20, b'ARC0', 0xFFF00000 | int(ty, 16) << 8 | (CS >> 32) & 255, CS & 0xFFFFFFFF, 3)
    z.writestr(i, open(os.path.join(TOP, src), 'rb').read())
def tree(src, name):
    for p, sub, fs in os.walk(os.path.join(TOP, src)):
        sub.sort(); sub[:] = [s for s in sub if s != 'images']
        for f in sorted(fs):
            q = os.path.join(p, f); r = os.path.relpath(q, os.path.join(TOP, src)); add(q, name + '/' + (r[:-4] if r[-4:-3] == ',' else r))
T = 'tests/pi3/'
add(T + 'ReadMe.txt', 'MWCPi3/ReadMe'); add('LICENSE', 'MWCPi3/LICENSE'); add('build/MWC-Pi3,ffa', 'MWCPi3/MWC')
for f in ('Step0,feb', 'Step1,feb', 'Step2,feb', 'Step3,feb', 'Check,fd1', 'Slice,fd1'): add(T + f, 'MWCPi3/' + f[:-4])
add(sys.argv[2], 'MWCPi3/swit', 'ff8'); tree('jobs/MWCJobs', 'MWCPi3/MWCJobs'); tree('cores/Utilities/!Cores', 'MWCPi3/!Cores')
z.close()
