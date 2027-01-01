# The native module's source

Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

`mwc.s`, one folder up, includes these files in this order, and is what `build.sh` assembles. They were one file up to 1.35.

| File | Lines | What is in it |
|---|---|---|
| `platform.s` | 92 | Macros for what differs between the Pi and the i.MX6: the counter, the timer and divides |
| `defs.s` | 831 | The SWI and error bases, SWI numbers, the layout of every block (workspace, scheduler, cores, threads, tasks), and the shared macros |
| `module.s` | 273 | The module header, its SWI names, \*Commands and their help, the error blocks, and which Pi this is |
| `init.s` | 638 | Starting the module: the checks, the workspace and the system variables |
| `init-a9.s` | 496 | i.MX6 only: its timers, errata, clock rate, and the counter emulation |
| `start-cores.s` | 594 | Starting the other cores, or taking them over from an older MWC |
| `filters.s` | 252 | The Wimp filters, the time core 0 has for its threads, and MWC_ReadCore0 |
| `final.s` | 205 | Stopping the module |
| `print.s` | 138 | Core 0: printing, and finding a task or thread |
| `tasks.s` | 553 | Core 0: stopping threads, and what is done when a program ends |
| `tables.s` | 676 | Core 0: the private page table each program with threads has |
| `page-moves.s` | 1,693 | Core 0: pages RISC OS moves or takes while threads run |
| `hub.s` | 823 | Core 0: the doorbell, callbacks, and the checks before RISC OS can be called |
| `serve.s` | 897 | Core 0: running SWIs for the worker cores |
| `pace.s` | 305 | Core 0: how much of its time the worker cores get, and its ticker |
| `swis.s` | 1,189 | MWC_ SWIs made on core 0 |
| `service.s` | 558 | The service calls MWC answers |
| `info.s` | 1,599 | `*MWCInfo`, and the ticker that runs every 2 cs |
| `commands.s` | 237 | `*MWCKill`, `*MWCWatchdog`, `*MWCDoorbell`, `*MWCL2Prefetch` and `*MWCClockHold` |
| `clock-a9.s` | 1,126 | The i.MX6: the clock cap and the supply voltage with their \*Commands, and the L2 prefetch (on a Pi the commands only say no) |
| `watch.s` | 635 | `*MWCWatch`, `*MWCHist`, `*MWCProbe` and the watchdog, on core 0 |
| `worker.s` | 672 | The worker cores: where they start, choosing a thread, and running it |
| `sched.s` | 449 | The scheduler, which every core shares: the queue, futexes and deadlines |
| `worker-swis.s` | 893 | The worker cores: SWIs done there, and sending the rest to core 0 |
| `worker-faults.s` | 658 | The worker cores: aborts, interrupts and the slice, and cleaning caches |
| `wd-screen.s` | 646 | The worker cores: the watchdog and the report it draws |
| `worker-a9.s` | 285 | i.MX6 only, every core: the L2 cache, doorbells, timers and divides |
| `stage1.s` | 157 | The first code another core runs |

- **Keep the order.** From `worker.s` to `worker-a9.s` is one block, which MWC copies and the other cores run. Core 0 calls parts of it too (`sc_` and `a9_` routines). It works wherever it's put, so code in it can't refer to anything outside it except as data handed to it.
- **The version** (`BUILD`) is in `mwc.s`.
- **A change that only moves code** should build the same bytes: `MWC_BUILD_DATE="30 Dec 2026" ./build.sh`, then `git status dist`.
- **Tests that need the source** read it with `tests/source.py`, which puts the files back together. `python3 tests/source.py` prints the whole.
- **A copy of MWC with its own changes to the old single file:** `python3 archive/split.py DIR`, run in that copy's folder, writes `DIR/mwc.s` and `DIR/src/`, cut in the same places.
