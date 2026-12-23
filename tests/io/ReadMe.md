# File reading tests

Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

Each is a Wimp program: `*<program> <file> <log>`. They only read. Build them with
riscos-crossdev, for example `arm-riscos-gnueabihf-gcc -O2 -static iofair.c`.

| Program | What it measures |
|---|---|
| `iotest.c` | Reading and working out a SHA-256, on core 0 and split with one worker |
| `iomulti.c` | The same with several workers |
| `iofair.c` | A worker reading with `OS_GBPB` at five block sizes, and how long core 0's program waits between polls |
| `iopread.c` | As `iofair`, with UnixLib's `pread` |

**With MWC before 1.19, `iofair` stops the desktop** for a few seconds at the bigger
sizes. That's the fault 1.19 mends. `iopread` can too, if it's linked with a
UnixLib before 5.0.3.17. Results: `results/b119/`.
