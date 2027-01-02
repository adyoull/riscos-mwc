# Who made what

Copyright (c) 2026-2027 Andrew Youll. MIT licence. Additions by Martin Eastwood.

MWC for the Titanium has three parts: MWC itself, Martin Eastwood's Titanium port, and what has been added to the port since. The commits show it too: Martin's files went in first, unchanged and under his name (`52bc336`), and every later change is a commit on top.

| | Who | What |
|---|---|---|
| **MWC** | Andrew Youll | The module the port is built on |
| **The Titanium port** | Martin Eastwood | What makes MWC run on a Titanium at all |
| **Since then** | Andrew Youll | Newer MWC versions, chip fault workarounds, core 0's doorbell, fixes and the test kit |

## From MWC (Andrew Youll)
The same source as on the Pi 4 and i.MX6: threads, the scheduler, the `MWC_` SWIs, calls to RISC OS from a worker core, each program's private page table, memory that moves, `*MWCInfo` and most of the other commands. Also MWCJobs and !Cores. Others who have helped with MWC are named in [`CHANGELOG.md`](../CHANGELOG.md).

## Martin Eastwood's
From [RiscOSOne/MWC](https://github.com/RiscOSOne/MWC) (`a8c02fa`, MIT licence), based on MWC 1.21. He tested it on a real Titanium.
- **Finding out that it's a Titanium:** `ti_identify`, `ti_platform`.
- **Starting core 1,** by the chip's own start-up and power registers: `ti_prepare_core`, `ti_start_core`.
- **Stopping it safely before a restart,** and **`*MWCReset`**: `ti_reset_command`, `ti_stop`, `ti_prereset`, `ti_reset_park`.
- **Core 1's interrupts,** and how core 0 wakes it: `ti_worker_enable`, `ti_worker_irq`, `ti_worker_eoi`, `ti_ring`.
- **The virtual timer** for core 1's time slices, and the other Titanium parts of the main source that these need (`PLAT_TI`).
- **The `MWC$TiTrial` check,** and the test log [`tests/Titanium.txt`](tests/Titanium.txt).

About 560 of the 940 lines of code in [`titanium.inc`](../titanium.inc) are his, and about 180 of the 280 Titanium lines in `mwc.s` and `src/`. (Counted by comparing with his files; comments and blank lines left out.)

## New since Martin's port (Andrew Youll)
- **Brought up from MWC 1.21 to 1.36.**
- **Core 0's doorbell:** core 1 can call core 0 at once, not at the next clock tick (`ti_door`, and its part of `ti_ring`).
- **Workarounds for chip faults:** ARM's 798181 (`a15_tlb`, `A15TLB`) and 799270, and TI's i878.
- **The clock's rate is measured** as MWC loads (`ti_rate`).
- **Safer failures:** core 1 is stopped again if a load fails (`ti_failed`), the ROM's start word is cleared (`ti_unboot`), a restart doesn't wait for ever, and `*RMKill MWC` says why it can't.
- **The Titanium lines in `*MWCInfo`** (`a15_info`).
- **Small changes inside Martin's routines,** marked in the source: in `ti_platform`, `ti_stop`, `ti_prereset`, `ti_worker_enable` and `ti_reset_park`.
- **Left out:** other ways of stopping core 1 that Martin's released module didn't use. They're in his repository.
- **The tests in `tests/a15`, and the kit** in [`kit`](kit/ReadMe.txt).

## What has run on a real Titanium
**Only Martin's own versions, based on MWC 1.21.** Nothing under "New since Martin's port" has yet. So if this test goes wrong, the fault is more likely to be in the newer work than in his.
