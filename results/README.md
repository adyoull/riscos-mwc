# Test results

Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

Logs and pictures from MWC's test runs, one folder to a version or a program.
The `.txt` files are the programs' own output and are kept as they were written.

`progress`: 1.18, 1.19, 1.20, 1.21 and 1.24 side by side, 26 December 2026 (`p` a Pi 4,
`a` an ARMX6; one folder a run). `O` is `mwcbench`, `A` to `C` sysbench cpu, threads and
memory, `Z` 7-Zip; the number is the version. `art/progress.py` reads them, and
[`docs/BENCHMARKS.md`](../docs/BENCHMARKS.md) says what they mean.

`slotback`: a program that gives slot memory back after its threads have ended
(`tests/capture/slotback.c`), 1.21 against 1.24. Without a last line "after", it crashed.

`b125`: 1.24 against a test build with two changes to cache cleaning, ARMX6, four runs each.
No gain, so the changes were dropped.
