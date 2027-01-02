# Copyright (c) 2026-2027 Andrew Youll. MIT licence (see LICENSE).
# The kit for a real Titanium: python3 titanium/kit/kit.py OUT.zip SWIT, where SWIT is tests/kernelswi built.
# First: sh build.sh. The module is dist/test/MWC-Ti.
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
T = 'titanium/kit/'
add(T + 'ReadMe.txt', 'MWCTi/ReadMe'); add('LICENSE', 'MWCTi/LICENSE'); add('titanium/CREDITS.md', 'MWCTi/Credits'); add('dist/test/MWC-Ti,ffa', 'MWCTi/MWC')
for f in ('Step1,feb', 'Step2,feb', 'Step3,feb', 'Step4,feb', 'Step5,feb', 'Timing,fd1'): add(T + f, 'MWCTi/' + f[:-4])
add('tests/pi3/Slice,fd1', 'MWCTi/Slice'); add('tests/errors/ErrCopy,ff8', 'MWCTi/ErrCopy'); add(sys.argv[2], 'MWCTi/swit', 'ff8')
tree('jobs/MWCJobs', 'MWCTi/MWCJobs'); tree('cores/Utilities/!Cores', 'MWCTi/!Cores')
z.close()
