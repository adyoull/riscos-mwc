# Which programs have a page: the page map

Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

When RISC OS moves a page of memory, MWC has to know whether a program with threads uses it. Up to 1.31 it searched every entry of every threaded program's page table, for each page, and while a slot that had grown was waiting to be looked at, or an ended program had left its record, it stopped every worker as well: about 1 ms a page on a Pi 4 with a 390 MB program. From 1.32 a map with a bit for each page answers first, and growth no longer stops the workers.

- **`pagemap_test.py`** runs both native builds' real code in an emulator, through random programs starting, growing, shrinking, ending and leaving their records, and pages moving. After each step every page in a table must have its bit, and the answer must be the one a full search gives. It also counts the instructions for a free page with a 390 MB program: about 1.1 million with every table searched, and 160 with the map.
- **`GrowMove`** (source `GrowMove.c`) runs on RISC OS, in a slot of 200 MB or more with 128 MB free: `GrowMove [log file]`. It times free pages claimed one by one while three threads run, before and just after the slot grows, then moves the threads' own pages as they write to them and checks every word. Make it as `tests/errors/ErrCopy` (its README).

On an ARMX6 at 852 MHz, a program of 300 MB with three threads, 2,048 free pages (30 Dec 2026):

| Microseconds a page | 1.30 (test) | 1.32 (test) |
|---|---|---|
| The slot as it was | 2,163 | 14 |
| Just after it grew | 3,544 | 19 |
| After it shrank again | 2,158 | 19 |

7,680 of the program's own pages were moved as its threads wrote to them, on each: no word wrong.

**Not on a Raspberry Pi 4 yet:** the one time `GrowMove` was started on one (with 1.30), the machine locked up within seconds, before the program had made its log file. The cause isn't known. Save your work first.
