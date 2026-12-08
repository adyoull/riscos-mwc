# MWC for RISC OS on Linux: prototypes

A separate MWC module for RISC OS on Linux, with the same name, SWIs and **version numbers** as native MWC (owner, 8 Dec 2026: "keep versions numbers aligned"). The design is in `../handoffs/2026-12-07-multicore-rol-testbed-mwc-for-riscos-on-linux-design.md`.

## Step 1: MWCL1 (8 Dec 2026). Passes in QEMU
`MWCL1,fff` is BASIC text; `MWCL1go,feb` runs it. Built and run in the rol-qemu-kit image (RISC OS on Linux 1.0.0018 generic, kernel 7.2.0-4, QEMU 8.2 TCG, Cortex-A76, `-smp 2`).

**What it does:**
- **Linux system calls from a RISC OS program** go through the HAL's gateway at `&20800038` (`SVC 0; BX lr`), which the seccomp filter lets through. getpid gave 105.
- **fork (syscall 2)** while the task is paged in. The child is the helper:
  - it has the task's Wimp slot (a `MAP_SHARED` memfd at &8000) mapped for good;
  - it inherits the seccomp filter;
  - it never makes a SWI.
- **Phase 1:** the helper counts in application space on another core. In 2 s, while BASIC spun on core 0, it counted 4.1 million.
- **Phase 2:** the task is a Wimp task polling. 3,554 polls in 3 s, and the helper kept counting (4.9 million).
- **Phase 3:** forwarded-call round trips. The helper sets a request word and `futex` waits on it (shared, not private); core 0 answers by clearing the word and `futex` waking it. 2,000 round trips at **75 µs each under TCG**; expect a few µs on a Pi.
- **The end:** core 0 kills the helper (`kill` 9) and reaps it (`wait4`), before the task's slot file is closed.

`MWCL1-result-qemu.txt` is the output.

**Not proved yet:**
- **Another task paged in** while the helper writes. Phase 2's desktop was idle; the helper's own mapping makes it safe by construction, but a test with a busy second task is still to do.
- **Dynamic areas:** they're private anonymous memory in RISC OS on Linux, so a helper can't share them yet.
- **SWIs from helper threads** (SIGSYS in the helper).
- **Waking RISC OS** from the helper without polling.
