# Memory a module maps with a Linux call of its own (RISC OS on Linux)

Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

- **`RawMap <log> [way]`** (`RawMap.c`): core 0 makes a memory file and maps it after the threads' process has begun, and worker threads read and write it. Then other memory goes to the same address, 20 times, and in the end it's unmapped. Way 0 closes the file at once, as Linux3D did up to 0.08; way 1 keeps it open; way 2 puts it behind a dynamic area with `OS_DynamicArea` 29, as Linux3D 0.09 does. To make it: as `tests/errors/ErrCopy`.
- **In QEMU, ROM 5.31-62, MWC 1.35 (31 Dec 2026):**

| Way | First use | Other memory at the same address |
|---|---|---|
| 0, file closed | the thread stops | the thread stops |
| 1, file kept open | right | WRONG: the thread still has the old memory |
| 2, dynamic area | right | right |

- **So a module that shares Linux memory with worker threads should use way 2.** RISC OS then tells every helper of each change. MWC can't open a mapping whose file is closed: Linux keeps `/proc/<pid>/map_files` for a process with special rights (CAP_SYS_ADMIN), and RISC OS hasn't got it (EPERM).
