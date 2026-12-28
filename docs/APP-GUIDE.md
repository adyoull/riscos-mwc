# Getting the most from MWC (1.27)

**Only one multicore module at a time.** Don't run MWC at the same time as any other module that uses the processor's other cores. They can't share them: the hardware won't work properly, and RISC OS will crash. To change from one to another, swap them in your boot sequence and restart.

**First rule:** an MWC program must still work single-cored, without MWC loaded. See "The rule" in [`DEVELOPER-GUIDE.md`](DEVELOPER-GUIDE.md). Everything below is about going faster when MWC *is* there.

Worker threads run user code at full speed. Every SWI they make that isn't answered on the worker goes to core 0, so the aim is to keep them away from core 0.

## Is MWC there?
- **Obey, !Run files, launchers and BASIC:** while MWC is loaded it sets three variables, removed when it goes:
  - `MWC$Version`, e.g. `1.27`;
  - `MWC$Level`, e.g. `17`;
  - `MWC$Cores`, worker cores + 1, e.g. `4`.

  For example: `If "<MWC$Level>" <> "" Then If <MWC$Level> >= 13 Then …`. The ROL MWC sets the same variables.
- **DDE C and BBC BASIC:** MWCJobs looks for MWC itself, and works without it ([its guide](../jobs/MWCJobs/Guide.md)).
- **C without UnixLib, on your own:** call `XMWC_Info`. V set means MWC isn't loaded. r1 is the worker count and r8 the interface level.
- **UnixLib programs:** let UnixLib decide. `sysconf(_SC_NPROCESSORS_ONLN)` gives worker cores + 1 when your threads will run on the workers, and 1 when they won't.

## Answered on the worker (no core 0)
MWC's own SWIs:
- FutexWait and FutexWake;
- Yield;
- CurrentCore;
- CacheOp;
- ReadCounter (level 15: the counter and its rate);
- ThreadExit and ResumeContext (level 14).

Plus two of RISC OS's:
- `OS_SynchroniseCodeAreas`: a range (r0 bit 0 set, up to 1 MB) is done by address and broadcast. Always give a range: the whole form goes through core 0 and cleans every core's cache (1.24);
- `OS_ReadMonotonicTime` (1.07): read from the kernel's own word.

Read the clock yourself with CNTVCT, in user mode, on the workers, and on core 0 from level 12. On a Pi 4 that's one instruction. On the A9 build it's emulated by MWC (a trap each), so prefer `MWC_ReadCounter` or `OS_ReadMonotonicTime` there if you read it very often. The PMU cycle counter can be read from user mode on the workers.

`Wimp_Poll` and `Wimp_PollIdle` from a worker are refused (error &82441B): poll from core 0.

## Answered in any task's turn (level 13)
These SWIs are served without waiting for your task's turn, but only if none of the registers they take point into application space (&8000 to &20000000):
- OS_ReadMemMapInfo;
- OS_Word 14;
- OS_ReadSysInfo;
- OS_ReadVarVal, OS_SetVarVal;
- OS_FSControl 37;
- Territory SWIs;
- OS_ChangeDynamicArea, for areas 256 and up;
- OS_DynamicArea 21 and 22;
- OS_PlatformFeatures 0 and 34;
- file SWIs on a handle that FileSwitch says is on a local disc (0.46): OS_GBPB 1–4, OS_BGet, OS_BPut, OS_Args 0–3, 5 and 6.

UnixLib's heap, mmap memory and thread stacks are all above &20000000. Other file SWIs (OS_File, OS_Find, and any on a network or image filing system) wait for your task's turn.

## Everything else waits for your task's turn
- **Batch the calls:** core 0 spends at most about 40% of its time serving, which is about 61,000 trivial SWIs a second, so use fewer, bigger calls. From 1.19 a long call no longer gets round that limit, and the limit is lifted when every task is idle.
- **Files:** the fastest way measured is for core 0 to read a big block at each poll (64 KB from an SD card, 256 KB from an SSD) and workers to do the work on it. See "Reading files" in the [developer guide](DEVELOPER-GUIDE.md#reading-files).
- **Wimp tasks:** set `MWC_SetForwardWord` and use the word as Wimp_Poll's poll word, so your task gets its turn as soon as a worker forwards a SWI.
- **Single-tasking (outside the desktop or a TaskWindow):** the desktop is frozen while you run. Use a TaskWindow for long jobs.

## Priority (level 16)
Every thread starts at priority 0. `MWC_SetPriority` sets one from -16 to 15. On the native builds a worker always runs the highest-priority ready thread, and a lower one passed over 16 times gets one turn, so nothing starves. Use it to keep a latency-sensitive thread (audio, input, a frame's last stage) ahead of bulk work, or to push background work (prefetching, indexing) below it: on a Pi 4, three busy threads at -1 got 14% of the time against three at 0. A new thread doesn't inherit its maker's priority. On RISC OS on Linux it becomes the thread's nice value, which shares by weight rather than strictly, and above 0 only works when the process may lower nice. !Cores 0.6 shows each thread's priority and can change it.

## Page moves (1.08, 1.09)
When the OS moves physical pages (a PMP claiming a specific page, the GPU or VPU taking memory), MWC stops only the threads of tasks whose memory includes a moving page, for about 20 µs on a Pi 4 and 99 µs on the i.MX6 (1.09). From 1.12 finding the tasks concerned is faster too (60 µs a move on a Pi 4, 245 µs on the i.MX6). Other programs' threads carry on. Nothing for a program to do; `*MWCInfo` shows the count and timings under "page moves".

If RISC OS crashes in the middle of a move, threads go on after 3 seconds (1.27). Your program needs no change, but the user should save and restart: `*MWCInfo` says "page moves that never ended".

## Threads and memory
- **Size thread pools to the worker count + 1** (`MWC_Info` r1) and block in futexes or condition variables, not spin loops.
- **Keep what core 0 touches between two polls to about 32 MB.** At `Wimp_Poll` RISC OS maps those pages out one by one, normally 4 to 5 ms a MB on the ARMX6 and up to 92 while workers stream memory. The desktop waits. Leave the big buffers to the workers, or work through them in pieces with a poll between.
- **Growing the slot** is cheap from 1.22: growing to 198 MB, 4 MB at a time, held one poll up for 7 s on the ARMX6 before, and 0.28 s now.
- **Touch newly grown memory on core 0 first**, if you can. A worker's first touch of it costs a round trip to core 0 to refresh its page table.
- **Main memory on the i.MX6 is slow.** Even with the L2 prefetch MWC turns on at load (1.15), core 0 on the ARMX6 reads main memory at about 393 MB/s, against 3,792 MB/s on a Pi 4. Its L2 is 1 MB, shared by all four cores. Threads that stream through large buffers gain less there than threads that work within the caches.
- **Faults:** without `UnixLib$MWCFaults 1`, a fault on a worker ends that thread and is reported on core 0. With it (level 14), your SIGSEGV/SIGILL handler runs on the faulting thread and can carry on (Java uses this).

## Measuring
- **`*MWCInfo`** (and `*MWCInfo reset`) shows:
  - the forwarded SWIs that cost most;
  - waits for core 0, in latency buckets;
  - how often serving was paused at the limit;
  - page moves: how many, how many held only some threads, and the hold and cache-clean timings (1.09);
  - code syncs;
  - late aborts: memory errors that arrived after the access that caused them (1.21).
- **`UnixLib$LockStats=<file>`** shows the callers that wait longest for UnixLib's big lock, and the malloc cache.
- **`UnixLib$Profile=<prefix>`** samples core 0 while workers wait.

---
Copyright (c) 2026 Andrew Youll. MIT licence (see [LICENSE](../LICENSE)).
