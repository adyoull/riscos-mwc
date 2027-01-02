# A failed call's error on a worker core

Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

- **`ErrCopy`** (source `ErrCopy.c`) runs on RISC OS: `ErrCopy [log file]`, in a slot of 4 MB. Three workers make calls that fail, wait a moment, and check that each error is still theirs, while core 0 makes others fail. It also checks that a block of the program's own comes back as it does on core 0, and that a thread's last four errors stay good. It fails if MWC isn't loaded, or if core 0 ran any of the work.
- To make it: `arm-riscos-gnueabihf-gcc -O2 -static ErrCopy.c mwcjobs.c -o e.elf`, with MWCJobs' `c.mwcjobs` and `h.mwcjobs` as `mwcjobs.c` and `mwcjobs.h`, then `elf2aif -e e.elf ErrCopy,ff8`.
- **`err_own_test.py`** runs the native builds' copy routine in an emulator, 6,000 cases each.

| MWC | Machine | Wrong of 6,000 |
|---|---|---|
| 1.27 | Pi 4 | 1,693 |
| 1.28 (test) | ARMX6 | 986 (with a shorter wait) |
| 1.27 | RISC OS on Linux, QEMU | 1,935 |
| 1.29 (test) | RISC OS on Linux, QEMU | 0, and 0 again |
| 1.30 (test) | ARMX6 | 0, and 0 again; 0 in a TaskWindow |
| 1.32 (test) | ARMX6 | 0, and 0 again; 0 and 0 in a TaskWindow |
| 1.32 (test) | Pi 4 | 0, and 0 again; 0 and 0 in a TaskWindow |
| 1.34 (test) | ARMX6 | 0, and 0 again; 0 and 0 in a TaskWindow |
| 1.34 (test) | Pi 4 | 0, and 0 again; 0 and 0 in a TaskWindow |
| 1.30 (test) | Pi 4 | 0, and 0 again; 0 and 0 in a TaskWindow |
| 1.36 (test) | ARMX6 | 0, and 0 again |
| 1.36 (test) | Pi 4 | 0, and 0 again |
