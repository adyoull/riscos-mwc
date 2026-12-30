# MWC for RISC OS on Linux: prototypes and the module

**Now (30 Dec 2026): ROL MWC 1.35, interface level 17**, the same version and level as native. A failed call keeps its own error, and a program that crashes inside a call for its thread no longer stops the others' threads being answered. 1.27: a thread that touches memory another has just mapped tries again, whatever access that memory allows (from a pull request by David Sharp). There was no 1.22, 1.23, 1.25 or 1.26 here, and 1.28 to 1.34 were tests. 1.24 mended threads that could fault at good memory in a new dynamic area, and refuses `*RMKill MWC` under a live program. 1.21 tells a program of a faulted thread only once the thread's state says so. 1.19 and 1.20 were 1.18 with the new number, and `MWC_CacheOp` 4, which has nothing to do here. 1.18 fixes thread control (suspend, kill, exit) and forwarded SWIs: see `src/README.md` and `../results/b118/`. 1.17 added thread priority, which here becomes each Linux thread's nice value (4 nice steps a priority step, weighted, not strict; above 0 needs CAP_SYS_NICE or RLIMIT_NICE): see `../INTERFACE.md`, "Level 16", and `../results/b117/`. 

The module is `MWC,ffa` here, and `!Boot.Resources.!Cores` holds it as `Modules.Linux`. `LoadMWC` there loads it when the IXSupport module is there, and since 1.16 it refuses to load on native hardware. It has been tested under QEMU; 1.21 and earlier ran on a Pi 4 too. [`src/README.md`](src/README.md) says how it works and how it differs from native.

The rest of this file is the history of how it got here.

A separate MWC module for RISC OS on Linux, with the same name, SWIs and **version numbers** as native MWC.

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

## Step 2: the module, MWC 0.44 (8 Dec 2026). Passes MWCL2 in QEMU
- `src/` is the source and `MWC,ffa` is the build; `src/README.md` says how it works and how it differs from native.
- `test/MWCL2,fff` (run by `MWCL2go`) passes. It covers:
  - threads in the helper, 100 forwarded OS_Byte calls, ReadMonotonicTime (same as core 0's);
  - FutexWait/Wake, result 42;
  - suspend (context pc right, counter held) and resume;
  - kill (state 4) and a fault (kind 4, address &FFFFFFF0).
- **sysbench (UnixLib rc46, `UnixLib$MWC 1`) runs, but on one core for now.**
  - UnixLib's thread stacks are in dynamic areas (for example &78C08000), which RISC OS on Linux doesn't share with the helper yet.
  - The module checks for this and refuses `MWC_ThreadCreate` with error &824419, so UnixLib falls back to its own threads and the results are correct.
  - An earlier build ran sysbench by falling back after a 2 s timeout for each thread. It never really ran on two cores.
- **Next:** ROM 5.31-34 gives every dynamic area a memfd, and the helper then maps them. After that, remap the Wimp slot when it grows, and test with a busy second task.

---
Copyright (c) 2026 Andrew Youll. MIT licence (see [LICENSE](../LICENSE)).
