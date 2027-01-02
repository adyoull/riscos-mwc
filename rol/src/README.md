# MWC 1.35 for RISC OS on Linux (module source), interface level 17

This is the RISC OS on Linux (ROL) build of MWC. It is its own module. The
native MWC in `Multicore/mwc` is the source of truth for the interface:

- the same SWI chunk (&5B140, ROOL's allocation; &5E700 before build 101) and names;
- the same interface level (17);
- the same version number (1.35, as native 1.35; since native 1.05 the version is the build number).

The aim is that programs behave the same on both.

## How it works

- **Core 0** is the RISC OS process. The module answers MWC SWIs there.
- **Aux threads** run in one helper process for each Wimp task:
  - The helper is forked from RISC OS the first time the task uses MWC, while the task is paged in.
  - Its threads are made with `clone(CLONE_VM|FS|FILES|SIGHAND|THREAD|SYSVSEM)`.
  - The task's Wimp slot is a memfd mapped `MAP_SHARED`, so the task and its threads see the same application memory.
- **Shared block:** thread records, counters and helper commands are in a memfd ("MWC shared"). The helpers inherit it through fork.
- **SWIs from an aux thread** reach the helper by the kernel's fast SWI entry (`prctl PR_RISCOS_SWI`), or by SIGSYS from seccomp if the fast entry isn't there.
  - **Answered in the helper:** MWC_Info, ThreadExit, FutexWait/Wake (Linux futexes), Yield, ThreadInfo, ReadCounter, CacheOp, CurrentCore, and OS_SynchroniseCodeAreas of a range (cacheflush). OS_ReadMonotonicTime goes to core 0 here (see below).
  - **Forwarded to core 0:** everything else, as native does:
    1. The helper sends SIGUSR2, which arrives as HAL IRQ 524.
    2. Core 0 adds a callback, which serves the request in the task's own turn.
    3. A centisecond ticker re-adds the callback while anything waits.
- **Kill / suspend / faults** use tgkill SIGUSR1 / SIGUSR2 and SEGV/BUS/ILL handlers.
  - The suspended context is saved like native: r0–r15, CPSR, FPSCR and D0–D31.
  - Fault records use native's kinds.

## 1.35 (30 Dec 2026): a crash inside a call for a thread

A program that crashes inside a SWI that core 0 runs for its thread ends without MWC's exit handler. Started from the desktop, it had a slot of its own, and no later program started in it, so its helper stayed and its serve was never over: **no thread of any program had a SWI answered after that**, and a program could freeze the desktop as it quit. (Native has ended such threads since 1.30.) Now:
- **`sweep_gone`,** as a program starts, ends the helpers of programs whose slot RISC OS has closed (`slot_gone`: the slot's file isn't among RISC OS's; -2 from `ros_fd_of` means it couldn't look, and nothing is ended).
- **`serve_callback`** looks at a serve that's still going at most twice a second, and the ticker sees that it does. If the program it was in has gone, the serve is over.
- **`serve_over`** ends the thread whose SWI it was, so that SWI is never run again in another program's turn.
- If a program crashes while a call for another program's thread runs in its turn, that thread ends too, and a lock it held stays held.
- A program that catches the crash and goes on keeps the serve open while its slot is. Native looks at core 0's stack for that; this build doesn't.

## 1.29 (a test; released in 1.35): a failed SWI's own error

`own_error` (`mwcl.c`), as native's `err_own`: core 0 copies a forwarded SWI's error to one of four blocks in the thread's record before it answers. Linux copies it (`process_vm_readv`), so an address that isn't mapped is left alone rather than being a fault.

## 1.27 (28 Dec 2026): one more case of new memory
**From David Sharp's pull request.** Between a thread's fault and `need`, another thread (or the helper's watcher) can map the page, and `need` then finds nothing to do (3). 1.24 went on if the page was there with every access allowed. Now it also goes on when the signal said that nothing was mapped (`SEGV_MAPERR`), whatever the access: the fault is out of date, and if the access isn't allowed, the next try says so (`SEGV_ACCERR`). `try_again` stops at 64 tries running at one place, each within a second of the last, because a 32-bit ARM Linux says `SEGV_MAPERR` for some faults at memory that is mapped.

Left as it is: memory mapped by another thread that isn't open to every access, when the fault was `SEGV_ACCERR`. RISC OS on Linux has no such areas that we know of.

Native 1.27's other changes don't apply here: Linux moves the pages, so there is no hold to give up, and it keeps the caches coherent.

## 1.24 (26 Dec 2026): new dynamic areas, code syncs, `*RMKill`
There was no 1.22 or 1.23 of this build. Most of the faults native 1.24 mends aren't here: Linux finds a sleeping thread by the memory's file, so a wake can't reach another task's thread at the same address, and suspend and kill are signals to the one thread. These were:
- **A thread could fault at good memory in a dynamic area made after its helper.** `ros_fd_of` found RISC OS's file by its inode number alone, and a file on a disc can have the same number. It checks the device too now (`mdev`).
- **Two threads touching such an area at the same moment:** one mapped it, and the other took its own fault for a real one and ended. `MWC_FutexWait` could say the address wasn't readable, and `MWC_FutexWake` could miss a sleeper, for the same reason. They look again now.
- **`*RMKill MWC`, or `RMLoad` over it, under a live program** went ahead, and left the program's exit handler pointing at freed memory. It's refused now, as on native. If only the helper of an ended program is left, it's still allowed. **The first change from 1.21 isn't protected:** 1.21's own code runs then, and lets itself be replaced under a live program. Quit programs that use MWC first.
- **`OS_SynchroniseCodeAreas` without a range, on a worker,** goes to core 0 now, as on native. Linux's `cacheflush` ends at the first page that isn't mapped, so the helper never did the dynamic areas. It's slow and holds up core 0, so give a range. A range with a page the helper hasn't mapped goes to core 0 too, and so does IXSupport's `cacheflush`. This comes from reading the source: QEMU's cache operations never fault, so it wasn't seen to go wrong there.

## 1.21 (25 Dec 2026): a fault's state before its word
- **`mwcl_end_fault` (`header.s`):** a faulted thread's state is 5 before its handle is in the task's fault word, then the forward word, then its joiners are woken. The word came first before, and core 0 could look, find no fault, and never look again (from UnixLib). It uses no stack after the state is stored, as a client may free it then.
- **`MWC_ThreadFree`** waits for `ending` to clear, so the word can't name a freed record.
- **A SWI from Thumb code** ends the thread the same way: its task wasn't told before.
- **Late aborts:** native's change has nothing to do here. Linux takes them.

## 1.20 (24 Dec 2026): `MWC_CacheOp` 4 (level 17)
Native 1.20 cleans every core's L1 data cache with it. Linux keeps the caches coherent, so here it returns with no error and does nothing, as operations 0 to 2 do.

## 1.19 (23 Dec 2026): version only
Native 1.19 limits long SWIs, refuses `OS_Exit` from a worker, and refuses on a Pi 2 or 3. This build has no serving limit, has refused `OS_Exit` since 1.18, and needs IXSupport, so none of it applies here.

**Threads that couldn't be made after many had come and gone** were RISC OS on Linux's fault, with MWC loaded or not: each thread stack or `mmap` block given back left its 100 MB of addresses reserved, until none were left. RISC OS 5.31-50 mends it.

**`MRS CPSR` in a program can stop a worker thread** (fault kind 1). NativeSupport rewrites it as the program loads, to a trap or to a branch that reads core 0's mode, and the helper has no handler for that. It leaves `_swix`'s form alone (only the flags used). MWCTest48 and 49 no longer use it; with the old ones, 1.18 and 1.19 fail alike.

## 1.18 (22 Dec 2026): thread control and forwarded SWIs
A review of 1.17 found most of these by reading; `MWCTest49` then reproduced the first three on 1.17 in QEMU.
- **Suspend straight after resume** could wait for ever. The stopped thread now sleeps on a count of its resumes (`resume`), so one between its look and its sleep isn't missed, and it says again that it's stopped.
- **Kill during a forwarded SWI** could leave the thread stuck, or run its SWI and bring it back to life. Core 0 now skips a thread that has ended, and `MWC_Kill` withdraws its request.
- **A finished thread used its stack after it said it had finished** (7 times in 1,000 in the test). `mwcl_end` (header.s) blocks signals, stores the state, wakes the joiners and exits from registers alone.
- **Priority:** an unprivileged thread can't raise its priority again. `set_prio` keeps what was applied, and reports that.
- **A SWI that never returned** (its program ended inside it) left core 0 "serving" for good, and no thread of any task was served again. `serve_over` ends that serve with the task that was paged in. OS_Exit, OS_ExitAndDie and OS_LeaveOS from a worker are refused.
- **A thread creation that timed out** could still start later, on a stack its maker had taken back. It's withdrawn now.
- **A program run after another in the same task** could inherit the first one's helper process, with its old mappings, if the first left without MWC's exit handler. Service_NewApplication now ends it, as native does.
- **OS_WriteS from a worker** crashed core 0: its text follows the SWI. It's now sent as OS_Write0.
- **Flags:** a forwarded SWI gets the thread's flags and returns N, Z and C.
- **Less work:** a SWI waiting for its own task's turn no longer makes `MWC_Core0Wait` in other tasks return at once, again and again; Linux's figures for a thread are read at most every 10 ms; `/proc/stat` is read once for all cores.

## 1.17 (21 Dec 2026): thread priority (level 16)
- **`MWC_SetPriority` (offset 28)** keeps the priority in `struct mthread` (`prio`) and sets the Linux thread's nice value with `setpriority(PRIO_PROCESS, tid)`: `mwcl_nice(p)` = -4p, clamped to -20..19. A thread that hasn't started yet gets it in `thread_begin`.
- **Above 0 needs the right to lower nice** (CAP_SYS_NICE or RLIMIT_NICE). If Linux refuses, the thread is set back to nice 0, and the priority still reads back as set.
- **A thread setting or reading its own priority** (r0 = 0 or its own handle) is answered in the helper, on the worker. Another thread's goes to core 0. r0 = 0 from core 0 is error 11, as native.
- **The "serving" word is saved and restored round each forwarded SWI,** so a serve nested inside another (a callback during a SWI) no longer leaves it 0 for the outer one.
- **Tested under QEMU, 2 workers:** every value -16..15 sets and reads back; shares as in `../../results/b117/`.

## 1.10 to 1.16 (19–20 Dec 2026): kept level with native

- **Version only, 1.10–1.15:** `*Help MWC`, `MWC_Info` r0, `MWC$Version` and `*MWCInfo` follow native. Native's work in these builds is for the i.MX6 (the GPT's WAITEN, slices following the clock, doorbells to the GIC, the exit clean by way, the L2 prefetch) or for native page moves (the faster scan), none of which applies here.
- **1.16: which machine.** `mod_init` looks up the IXSupport module (OS_Module 18) before it reads the kernel's syscall gateway at `&20800038`. On native hardware IXSupport isn't there, so the module refuses (error &824400, "this build is for RISC OS on Linux") without reading an address that may not be mapped. Native 1.16 refuses the other way round when IXSupport is there, and `LoadMWC`, in `!Boot.Resources.!Cores`, tries the builds in turn, so one `!Cores` (`Modules.Linux` is this build) serves every machine.
- **Tested under QEMU, 3 cores, 20 Dec:** both native builds refused; `LoadMWC` loaded this one; `MWC$Version` 1.16; fres passed (20,000 faults handed to the thread). Results: `results/b116/`.

## 1.09 (19 Dec 2026): brought level with native 1.09

- **Version 1.09:** `*Help MWC`, `MWC_Info` r0 (109), `MWC$Version` ("1.09") and `*MWCInfo` all say 1.09, as native. The interface is unchanged: level 15, the same 28 SWIs.
- **Native's other commands are here too,** so launchers and scripts written for native MWC behave the same:
  - `*MWCKill <handle> | all` works as native's: it stops one thread (handle in hex) or all of them, through the same code as `MWC_Kill`.
  - `*MWCWatchdog`, `*MWCProbe`, `*MWCHist`, `*MWCWatch`, `*MWCDoorbell`, `*MWCClockHold`, `*MWCVoltage` and `*MWCClockCap` are accepted with native's syntax and say they aren't needed here.
- **Native work from build 88 to 1.09 that doesn't apply here, and why:**
  - page moves: the narrowed holds and `MWC$PageHold` (1.07, 1.09), the cache clean before a move (1.08), the doorbells that stop held threads at once and the patch list (1.09). Threads share the slot through a memfd, and Linux moves pages and keeps the caches coherent itself;
  - the clock hold and cap, `*MWCVoltage`, the Cortex-A9 errata and SCU bits (builds 95–106): Linux runs the cores and sets their speed;
  - core 0's interrupt and exception history, the callback frame guard and the interrupt-to-callback check (builds 90–99): diagnostics for the ARMX6's 0 A.D. crashes, on native hardware;
  - OS_ReadMonotonicTime on the workers (1.07): it goes to core 0 here, which UnixLib relies on.
- **Tested under QEMU, 2 cores (core 0 + 1 worker), 19 Dec:** `*Help MWC`, the MWC$ variables, MWCTest21a, 30, 31, filet2 (6,111 reads), fres (20,000 faults, after fixing the test's own stale SWI number), and the new MWCTest109k (`*MWCKill` by handle and `all`) pass. Each hardware command answers with its name. MWCTest19a's thread starts take about 1.9 ms under QEMU's emulation, as before (its deadlines are on time). Results: `results/rol-1.09-qemu-2cores-19dec.txt`.
- **Left as it was:** build 89 keeps SPSR_svc across the OS_AddCallBack that MWC's doorbell interrupt and ticker make. Here the IRQ 524 handler and the ticker make the same call. But the port emulates the processor modes (its HAL PSR device), and native measured that MWC wasn't a source of such changes, so it isn't copied without testing on the port.

## 0.47 (15 Dec 2026): brought level with native 0.47 build 87

- **Interface level 15:** `MWC_ReadCounter` returns the counter's rate in r2, on core 0 and in the helper (answered there without core 0, as native answers it on a worker).
- **`*MWCInfo`** says 0.47. It shows the last thread fault that ended its thread, with every register as at the fault (native build 86). `*MWCInfo reset` clears the forward timings and the "waiting for their task's turn" list.
- **Native 0.47 changes that don't apply here, and why:**
  - the 40% serving budget and its pauses (builds 73, 77, 81): this build serves every waiting SWI in each callback, with no budget;
  - checking file handles only when needed (build 82): this build already checks them only for another task's file SWIs;
  - lazy task swapping, the &8000 task check and page-move patching (builds 84, 85, 87): threads share the slot through a memfd, not private page tables;
  - the CPU clock hold, the Cortex-A9 build and its doorbells: Linux schedules the cores and sets their speed.
- **What the cores and threads are doing, from Linux** (so !Cores works here): `MWC_ReadStats` fills each worker core's busy time (its CPU's from `/proc/stat`, so it includes any Linux work on that CPU, not only MWC threads) and the MWC thread running on it. `MWC_EnumThreads` and `MWC_ReadThread` give each thread's last core and its CPU time, from `/proc/<helper>/task/<tid>/stat`; a thread's time goes to the core it was last on. `MWC_ReadCore0` gives core 0's time per Wimp task, measured as native does with Wimp filters: a post-filter starts a task's turn when Wimp_Poll returns to it and a pre-filter ends it at its next Wimp_Poll. The current turn is already included, so words 6/7 are 0. The Wimp's and idle time is the counter less the RISC OS thread's CPU time, because that thread sleeps in Linux when there is nothing to do. The filters are registered at start and on Service_FilterManagerInstalled, and a task's entry is dropped at Service_WimpCloseDown. `test/MWCTest32` lists the entries.
- Tested under QEMU (ROL test bed): MWCTest21a, 29, 30 and 31 pass. MWCTest19a's thread starts take about 2 ms there (Linux threads under QEMU's emulation), against native's 0.5 ms limit; its futex deadlines are on time.

## Differences from native (all allowed by the interface)

- **The thread pointer is TPIDRURW.** `MWC_Info` returns r6 = 1, which native's INTERFACE.md reserves for RISC OS on Linux. On ROL, TPIDRURO is the HAL's vcpu pointer. UnixLib reads r6.
- **The counter rate depends on the host.** `MWC_Info` r2 gives it: 62.5 MHz under QEMU virt, 54 MHz on a Pi.
- **Workers** = the CPUs Linux gives RISC OS's process, minus one.

## Dynamic areas (ROM 5.31-34 and later)

From ROM 5.31-34, every dynamic area that isn't a PMP or sparse is a `MAP_SHARED` memfd.

- **Areas made before the helper's fork** are the same memory in the helper already.
- **An area made after the fork** isn't mapped in the helper until something needs it. The helper then maps it at the same address:
  1. It finds the area's mapping in `/proc/<pid>/maps` of RISC OS's process.
  2. It finds the fd that is the same file by scanning `/proc/<pid>/fd` and matching inodes. Numbers aren't always 1024 and up: with a low fd limit they're below that.
  3. It opens `/proc/<pid>/fd/N` and maps it `MAP_SHARED|MAP_FIXED`.
- **When an area gets mapped:**
  - at `MWC_ThreadCreate`, for the stack and thread block;
  - on a fault (SEGV_MAPERR);
  - when a futex call gets EFAULT.

  A private mapping in the helper at that address (RISC OS's reservation of address space, inherited at the fork) is replaced.
- **PMP areas** (OS_DynamicArea 21–25; UnixLib's blocks of 64 KB and over): each page is mapped from the area's memory file. A fault on a page (SEGV_MAPERR, or SEGV_ACCERR on an inherited PROT_NONE reservation) maps RISC OS's line there, with its file offset.
- **Keeping mappings the same as RISC OS's:** after a helper thread's forwarded OS_DynamicArea or OS_ChangeDynamicArea, and on Service_DynamicAreaRemove (&91), the helper compares all its memory-file mappings with RISC OS's. It unmaps any that differ (another file, or another page of it), and the next touch maps them again.
- **RISC OS's map generation word (ROM 5.31-35 on):** word 0 of the memfd "ROL map generation". RISC OS bumps it, with a shared FUTEX_WAKE, at every PMP PhysOp or LogOp, every PMP removal and every AlterFile.
  - Each helper has a watcher thread that FUTEX_WAITs on it and resyncs at once. So a PMP page that core 0 maps, moves or unmaps reaches the workers straight away, as with native's shared page tables.
  - Until RISC OS makes the file, at its first PMP change, the watcher looks for it every 50 ms.
  - On 5.31-34 there's no word, so a page moved on core 0 is seen only at the next sync point.
- **Protection follows RISC OS's:** PMP pages marked unavailable (PROT_NONE) are PROT_NONE in the helper too.
- **Memory RISC OS keeps private can't be shared:** the system heap, sparse areas, and every area on ROMs before 5.31-34.
  - If a thread's stack or thread block is there, `MWC_ThreadCreate` fails with &824419 and UnixLib uses its own threads.
  - If a thread touches such memory later, it faults, as it would on native if the memory weren't there.

## Forwarded SWIs

- **Level 13, as native 0.44:** a forwarded SWI that needs no Wimp context is served in any task's turn. That means one of RISC OS's own SWIs that doesn't depend on the task (OS_ReadMonotonicTime, OS_File, OS_Args, OS_BGet/BPut, OS_GBPB, OS_Find, OS_Read/SetVarVal, OS_ReadMemMapInfo, OS_ReadSysInfo, OS_DynamicArea, OS_ChangeDynamicArea not of area -1, OS_FSControl 37, Territory_*), with none of the registers it takes inside application space. `needs_no_task` in mwcl.c; native's `isfree` matches it.
- **Finding the paged-in task:** by Wimp handle when exactly one helper has it. Otherwise `/proc/self/maps` is read: 220 → 11 µs.
- **`MWC_Core0Wait`** waits with `futex_waitv` on the caller's word and on the "a call waits" word, which the helper wakes.
- **After a forwarded OS_DynamicArea call,** the thread waits for its helper's watcher to have synced to RISC OS's generation, rather than syncing again itself.
- **`sync_all`:**
  - keeps its scratch memory, so there are no mmap/munmap TLB shootdowns;
  - runs one at a time per helper;
  - takes about 1.3 ms under QEMU (was 2.5–4.3 ms).
- **Smaller speed-ups:** RISC OS fds are cached by inode (one stat to check), and `self()` uses a tid index.

- **Which SWIs are answered in the helper, as native answers them on the worker:**
  - MWC's own (as INTERFACE.md's table);
  - OS_SynchroniseCodeAreas of a range (1.24: the whole form goes to core 0).
- **Every other SWI goes to core 0, as on native.** That includes OS_ReadMonotonicTime: UnixLib uses a forwarded one to wake core 0 for an aux thread's exit or signal. Until 9 Dec this build answered it in the helper, so the forward word was never set and Strada's tasks didn't end.
- **The one ROL-only exception:** IXSupport_LinuxSyscall for calls that don't depend on the process is made in the helper. These are gettimeofday, sched_yield, nanosleep, clock_gettime/getres/nanosleep and their 64-bit forms, getrandom, and ARM's `cacheflush` (&F0002), which Strada's JIT uses for OS_SynchroniseCodeAreas on ROL. Native has no IXSupport. `*MWCInfo` counts these, and lists the others sent to core 0 by number.
- **The forward word** (MWC_SetForwardWord) is set by the helper when a thread forwards a SWI or faults, as native's worker does. It's in the RMA, which the helper shares from ROM 5.31-34; otherwise core 0 sets it as it serves.

- **Served at the start of every core-0 MWC SWI** while any are waiting, as well as by the callback (SIGUSR2, which arrives as IRQ 524, and a centisecond ticker). A program waiting on core 0 in a loop of MWC calls, like UnixLib's big-lock wait, still lets its threads' SWIs through.
- **The pending flag is in the shared block,** not the module's statics.

## Map changes by range (ROM 5.31-36)

ROM 5.31-36's generation page holds a ring of the last 64 changes, each {g, start, end, kind}. For each new generation the watcher re-maps only [start, end) (`sync_by_ring`, `sync_range`):
- it reads RISC OS's maps only as far as `end`;
- it maps each memory-file piece from its file;
- it unmaps what RISC OS doesn't have there.

It falls back to the full `sync_all` if an entry has been overwritten, or if more than 64 changes have gone by. On 5.31-35, whose ring size word is 0, it always does the full resync.

## The ticker (9 Dec fix)

`OS_CallEvery` with r0 = 0 never called the ticker on ROL. So a forward that arrived while another task was paged in was never served once its own task slept in Wimp_Poll (Strada's rc47 hang). Now r0 = 1, every 2 cs. `*MWCInfo` shows "ticker on, ticks N" and whether IRQ 524 is claimed.

## The helper's fds

Right after the fork, the helper closes every fd but 0–2 (`close_range`, or a /proc scan on old kernels). The fork copies all of RISC OS's fds: every task's sockets and open files. A copy held open would keep a socket's other end from seeing EOF, and Strada's WebKit tasks never ended (9 Dec). The helper's mappings keep their own files alive.

## Tasks

- **A task is known by its application space, as on native.** Native uses the page behind &8000; here it's the inode of the Wimp slot file mapped at &8000. The Wimp handle isn't the key, because a program started from a task has its parent's handle until it calls Wimp_Initialise.
- **Service_WimpCloseDown with r0 ≠ 0** (Wimp_Initialise by a program run from task r2) is ignored, as native does. Before 8 Dec evening this build ended the parent's helper there.
- **A helper is ended with SIGKILL**, then reaped by polling with WNOHANG, never with a blocking wait4. If RISC OS's process ignores SIGCHLD, a blocking wait4 waits for every child, including other tasks' helpers.

## Cores

- **Core 0 is the first CPU RISC OS may use.** Each helper sets its affinity to the other CPUs, so threads run on worker cores 1 to n, as native's run on cores 1–3.
- **`MWC_CurrentCore` gives the worker core number,** 1 to `MWC_Info`'s r1. Linux moves threads between the worker cores as it likes.

## Build and test

Build:

    make RISCOS_TOOLCHAIN=/opt/rcd/riscos-crossdev-toolchain-1.15-mwc4-x86_64-linux

This produces `out/MWC,ffa` and checks that the module is position-independent.

Tests:

- 1.24: `test/MWCL6` (new areas, code syncs, kill), `MWCL7` (futex wakes with two copies running as Wimp tasks: `MWCL7 A <results>` and `MWCL7 B <results>`), `MWCL8` (a slot that grows and shrinks) and `MWCL9` (`*RMKill`).
- `test/MWCL10.c`: a program with UnixLib threads quits while they do every kind of thing. It found two faults in UnixLib, not in MWC (29 December).
- Convert the C tests with `elf2aif -e`. Without `-e` the program has no abort handler for its stack, and a test that had passed ended with "UnixLib detected recursion of signal SIGSEGV". `MWCL6` and `MWCL7` were built that way until 29 December.
- `test/MWCL3` (2 or more workers) shows three threads running at once on different worker cores and moving between them.
- `test/MWCL2,fff` (BASIC, run by `MWCL2go`) covers:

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
