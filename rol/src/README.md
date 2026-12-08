# MWC 0.44 for RISC OS on Linux (module source)

This is the RISC OS on Linux (ROL) build of MWC. It is its own module. The
native MWC in `Multicore/mwc` is the source of truth for the interface:

- the same SWI chunk (&5E700) and names;
- the same interface level (12);
- the same version number (0.44, released together with native 0.44).

The aim is that programs behave the same on both.

## How it works

- **Core 0** is the RISC OS process. The module answers MWC SWIs there.
- **Aux threads** run in one helper process for each Wimp task:
  - The helper is forked from RISC OS the first time the task uses MWC, while the task is paged in.
  - Its threads are made with `clone(CLONE_VM|FS|FILES|SIGHAND|THREAD|SYSVSEM)`.
  - The task's Wimp slot is a memfd mapped `MAP_SHARED`, so the task and its threads see the same application memory.
- **Shared block:** thread records, counters and helper commands are in a memfd ("MWC shared"). The helpers inherit it through fork.
- **SWIs from an aux thread** reach the helper by the kernel's fast SWI entry (`prctl PR_RISCOS_SWI`), or by SIGSYS from seccomp if the fast entry isn't there.
  - **Answered in the helper:** MWC_Info, ThreadExit, FutexWait/Wake (Linux futexes), Yield, ThreadInfo, ReadCounter, CacheOp, CurrentCore, OS_SynchroniseCodeAreas (cacheflush) and OS_ReadMonotonicTime (from the counter).
  - **Forwarded to core 0:** everything else, as native does:
    1. The helper sends SIGUSR2, which arrives as HAL IRQ 524.
    2. Core 0 adds a callback, which serves the request in the task's own turn.
    3. A centisecond ticker re-adds the callback while anything waits.
- **Kill / suspend / faults** use tgkill SIGUSR1 / SIGUSR2 and SEGV/BUS/ILL handlers.
  - The suspended context is saved like native: r0–r15, CPSR, FPSCR and D0–D31.
  - Fault records use native's kinds.

## Differences from native (all allowed by the interface)

- **The thread pointer is TPIDRURW.** `MWC_Info` returns r6 = 1, which native's INTERFACE.md reserves for RISC OS on Linux. On ROL, TPIDRURO is the HAL's vcpu pointer. UnixLib reads r6.
- **The counter rate depends on the host.** `MWC_Info` r2 gives it: 62.5 MHz under QEMU virt, 54 MHz on a Pi.
- **Workers** = the CPUs Linux gives RISC OS's process, minus one.

## Known gap: memory in dynamic areas (waits for ROM 5.31-34)

Ordinary dynamic areas are `MAP_PRIVATE` in the RISC OS process:

- An area made **after** the helper's fork isn't in the helper at all.
- An area made **before** it is a stale private copy.

So a thread whose stack or thread block is in a dynamic area can't run correctly yet.

**What the module does now:** before cloning, the helper checks in `/proc/self/maps` that the thread's stack and thread block are in shared mappings. If not, `MWC_ThreadCreate` fails with "MWC: the thread's stack isn't in memory RISC OS on Linux shares with threads yet (a dynamic area)" (&81A519).

**Effect on UnixLib:** its pthreads stacks are in dynamic areas (&7xxxxxxx), so UnixLib falls back to its single-core threads. Programs still work, but don't use the other cores yet.

**The fix, as agreed with ROL-Testbed:**

1. ROM 5.31-34 gives every non-PMP area a memfd mapped at its maximum size.
2. A new OS_DynamicArea reason returns the area's fd.
3. The helper maps each area through `/proc/<pid>/fd/N`.

Another gap is still to do: when the Wimp slot grows after the fork, the helper must remap it.

## Build and test

Build:

    make RISCOS_TOOLCHAIN=/opt/rcd/riscos-crossdev-toolchain-1.15-mwc3-x86_64-linux

This produces `out/MWC,ffa` and checks that the module is position-independent.

Test with `test/MWCL2,fff` (BASIC, run by `MWCL2go`). It covers:

- thread creation and running;
- 100 forwarded SWIs;
- ReadMonotonicTime;
- FutexWait/Wake;
- results;
- suspend and resume;
- kill;
- a fault.

Set `MWC$Trace` to 1 before loading to get "MWC: …" lines on Linux's stderr (the serial log under QEMU).

Copyright (c) 2026 Andrew Youll. MIT licence.
