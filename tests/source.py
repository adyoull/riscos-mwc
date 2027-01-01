# Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
# The native module's whole source, as the assembler reads it: mwc.s with its src/ files in place.
import os, re
TOP = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
def lines(name='mwc.s'):
    for l in open(os.path.join(TOP, name), encoding='utf-8'):
        m = re.match(r'\s*\.include "(src/[^"]+)"', l)
        if m: yield from lines(m[1])
        else: yield l
if __name__ == '__main__': print(''.join(lines()), end='')
