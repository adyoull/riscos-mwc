#!/usr/bin/env python3
# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
# Puts the copyright into PNG files (a tEXt chunk; the picture isn't touched):
#   python3 art/stamp.py FILE.png ...
import struct, sys, zlib
TEXT = b'Copyright\0Copyright (c) 2026 Andrew Youll. MIT licence.'
for f in sys.argv[1:]:
    d = open(f, 'rb').read()
    if d[:8] != b'\x89PNG\r\n\x1a\n' or TEXT in d: continue
    c = b'tEXt' + TEXT
    open(f, 'wb').write(d[:33] + struct.pack('>I', len(TEXT)) + c + struct.pack('>I', zlib.crc32(c)) + d[33:])
