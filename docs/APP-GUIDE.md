# Getting the most from MWC (0.47)

**First rule:** an MWC program must still work single-cored, without MWC loaded. See "The rule" in [`DEVELOPER-GUIDE.md`](DEVELOPER-GUIDE.md). Everything below is about going faster when MWC *is* there.

Worker threads run user code at full speed. Every SWI they make that isn't answered on the worker goes to core 0, so the aim is to keep them away from core 0.

## Is MWC there? (0.47)
- **Obey, !Run files, launchers and BASIC:** while MWC is loaded it sets three variables, removed when it goes:
  - `MWC$Version`, e.g. `0.47`;
  - `MWC$Level`, e.g. `14`;
  - `MWC$Cores`, worker cores + 1, e.g. `4`.

  For example: `If "<MWC$Level>" <> "" Then If <MWC$Level> >= 13 Then …`. The ROL MWC sets the same variables.
- **C without UnixLib:** call `XMWC_Info`. V set means MWC isn't loaded. r1 is the worker count and r8 the interface level.
- **UnixLib programs:** let UnixLib decide. `sysconf(_SC_NPROCESSORS_ONLN)` gives worker cores + 1 when your threads will run on the workers, and 1 when they won't. (Making that automatic, with no code in the program, is proposed to UnixLib: `Multicore/handoffs/2026-12-12-multicore-unixlib-mwc-automatic-like-risc3d.md`.)

## Answered on the worker (no core 0)
MWC's own SWIs:
- FutexWait and FutexWake;
- Yield;
- CurrentCore;
- CacheOp;
- ResumeContext (level 14).

Plus `OS_SynchroniseCodeAreas`: a range (r0 bit 0 set, up to 1 MB) is done by address and broadcast.

Read the clock yourself with CNTVCT, in user mode, on the workers, and on core 0 from level 12. The PMU cycle counter can be read from user mode on the workers.

## Answered in any task's turn (level 13)
These SWIs are served without waiting for your task's turn, but only if none of the registers they take point into application space (&8000 to &20000000):
- OS_ReadMonotonicTime, OS_ReadMemMapInfo;
- OS_Word 14;
- OS_ReadSysInfo;
- OS_ReadVarVal, OS_SetVarVal;
- OS_FSControl 37;
- Territory SWIs;
- OS_ChangeDynamicArea, for areas 256 and up;
- OS_DynamicArea 21 and 22.

UnixLib's heap, mmap memory and thread stacks are all above &20000000. Since 0.45f / 0.44a, file SWIs (OS_GBPB, OS_File, OS_Find, OS_Args, OS_BGet, OS_BPut) wait for your task's turn again.

## Everything else waits for your task's turn
- **Batch the calls:** core 0 spends at most about 40% of its time serving, which is about 61,000 trivial SWIs a second, so use fewer, bigger calls.
- **Wimp tasks:** set `MWC_SetForwardWord` and use the word as Wimp_Poll's poll word, so your task gets its turn as soon as a worker forwards a SWI.
- **Single-tasking (outside the desktop or a TaskWindow):** the desktop is frozen while you run. Use a TaskWindow for long jobs.

## Threads and memory
- **Size thread pools to the worker count + 1** (`MWC_Info` r1) and block in futexes or condition variables, not spin loops.
- **Touch newly grown memory on core 0 first**, if you can. A worker's first touch of it costs a round trip to core 0 to refresh its page table.
- **Faults:** without `UnixLib$MWCFaults 1`, a fault on a worker ends that thread and is reported on core 0. With it (level 14), your SIGSEGV/SIGILL handler runs on the faulting thread and can carry on (Java uses this).

## Measuring
- **`*MWCInfo`** (and `*MWCInfo reset`) shows:
  - the forwarded SWIs that cost most;
  - waits for core 0, in latency buckets;
  - how often serving was paused at the limit;
  - holds for page moves, and code syncs.
- **`UnixLib$LockStats=<file>`** shows the callers that wait longest for UnixLib's big lock, and the malloc cache.
- **`UnixLib$Profile=<prefix>`** samples core 0 while workers wait.
