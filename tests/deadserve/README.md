# A program that crashes inside a call for its thread

Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

- **`DeadServe die`** makes RISC OS crash in a call that core 0 is running for a worker (a wrong MessageTrans call), while other threads run, wait or are queued. The program ends with a report.
- **`DeadServe check LOG`**, in a slot of the same size, then has threads of its own do 60 items, and adds a line to LOG: PASS if all were done and MWC has no stuck thread. Run it several times: which memory it gets isn't certain.
- To make it: as `tests/errors/ErrCopy` (its README).
- **`deadserve_test.py`** runs both native builds' real code for all of this in an emulator, with the programs that must be left alone: in a TaskWindow, parked, in the desktop, or that got over the crash.
- **On the ARMX6 with 1.30 (test, 30 Dec 2026):** two crashes with `die`, each followed by six checks: all 12 PASS, no stuck thread. `*MWCInfo` says 4 threads were ended whose call never came back. Another program's three threads, waiting all the while, weren't touched. One more check, in a TaskWindow: PASS.
- **On the Pi 4 with 1.30 (test, 30 Dec 2026):** the same: two crashes, 12 checks after them all PASS, no stuck thread, 4 threads ended, the other program's three not touched, and PASS in a TaskWindow.
- **On the ARMX6 and the Pi 4 with 1.32 (test):** the same again on each, all 12 PASS, and no ended program's record left in `*MWCInfo` at the end. (1.30 left one on the Pi 4, which slowed every page move: `tests/pagemap`.)
- **On the ARMX6 and the Pi 4 with 1.34 (test):** two before the crashes, 12 after them and 30 more, one after another: all 44 PASS on each. An ended program's table is given back as the next one starts, and free memory was the same to the kilobyte after each of the last five groups of six.
- **On the ARMX6 and the Pi 4 with 1.36 (test):** two before the crashes and 12 after them: all 14 PASS on each.
- **`DeadServe die2`** crashes in a call that any program's turn may run, and **`DeadServe serve LOG SECS`,** started from the desktop beside the others, has two threads make calls on core 0 all the while. PASS if calls were still being answered in its last five seconds.
- **RISC OS on Linux (QEMU, ROM 5.31-62, 30 Dec 2026):** with 1.34 (test), after one crash of a program started from the desktop, no thread had a call answered again: `check` failed (one thread stuck), and a program froze the desktop as it quit. With 1.35 (test): `die` and `die2` with `serve` beside them, 13 checks all PASS, `serve` PASS (about 143,000 calls), nothing left in `*MWCInfo`, and 18 quits with busy threads after that, all clean.
