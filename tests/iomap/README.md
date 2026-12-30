# Reading memory-mapped IO from a worker thread

Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

- **`IOMap <log> <physical address> <offset>`** (`IOMap.c`) reads a register that counts, from a thread on each worker core. It only reads. To make it: as `tests/errors/ErrCopy` (its README).
- **On the Pi 4 with 1.34 (test, 30 Dec 2026),** the system timer (`FE003000 4`): PASS. All three workers read it, mapped by core 0 or asked for by the thread itself. A page mapped in the ordinary way, for privileged code only, stopped the thread.
- **Why:** everything from &20000000 up is in RISC OS's own page tables, which the worker cores share. Threads run in user mode, so the page needs user access: `OS_Memory` 13 with bit 17 set, and the access in bits 24 to 27 (0 to read and write, 1 to read).
