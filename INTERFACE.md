# MWC interface, level 1 (frozen 2026-12-01; exit-handler rule tightened the same day at UnixLib's request)

The contract between MWC and its clients (UnixLib first). Implemented by MWC
0.02 (worker build 7) and tested on a Pi 4. Additions after this get a
higher interface level (`MWC_Info` r8); nothing below changes meaning.

## SWI numbers
SWIs are fixed by **offset** in MWC's chunk. The chunk isn't allocated yet
(placeholder &5E700). Use the names (`OS_SWINumberFromString`, or `SYS
"MWC_..."`), or `MWC_Info`'s r7 + offset. **Don't hard-code &5E700.** In
code that runs on an aux thread, use the X form (chunk + offset + &20000).

| Offset | Name | Where it can be called |
|---|---|---|
| 0 | MWC_Info | anywhere |
| 1 | MWC_ThreadCreate | core 0; aux (goes through core 0) |
| 2 | MWC_ThreadExit | aux only |
| 3 | MWC_FutexWait | aux (sleeps); core 0 returns 2 at once |
| 4 | MWC_FutexWake | anywhere |
| 5 | MWC_Yield | aux; on core 0 does nothing |
| 6 | MWC_ThreadInfo | anywhere |
| 7 | MWC_ThreadFree | anywhere |
| 8 | MWC_Kill | anywhere |
| 9 | MWC_Park | core 0 only (an error from one of the task's own threads) |
| 10 | MWC_Resume | core 0 |
| 11 | MWC_TaskExit | core 0 only (an error from one of the task's own threads) |
| 12 | MWC_Refresh | core 0 |
| 13 | MWC_SetFaultWord | core 0 |
| 14 | MWC_ReadCounter | core 0 (aux threads read CNTVCT themselves) |

"Aux" means a thread made by `MWC_ThreadCreate`, running on a worker core.
"Core 0" means the task's own (main or UnixLib-scheduled) threads.

## Detecting MWC
`XMWC_Info` failing (V set) means no MWC: keep every thread on core 0. MWC
refuses to load where it can't run, so a loaded MWC always has at least one
worker core.

## Registers
Every MWC SWI keeps every register it doesn't return (r1–r3 included), as
RISC OS SWIs do. (0.01 changed r1–r3 in some core-0 SWIs: fixed in 0.02.)

## The SWIs
**MWC_Info** → r0 module version (1 = 0.01, 2 = 0.02), r1 worker cores, r2 counter
frequency (Hz), r3/r4 the counter at MWC's start (low, high), r5
`OS_ReadMonotonicTime` at the same moment (cs), r6 the thread-pointer
register (0 = TPIDRURO; 1 = TPIDRURW, reserved for RISC OS on Linux), r7 SWI
chunk base, r8 interface level (1).

**MWC_ThreadCreate**
- **In:**
  - r0 entry address (bit 0 set: Thumb);
  - r1 argument (the thread's r0);
  - r2 initial sp (8-byte aligned, top of a stack that is **already mapped**: commit it first);
  - r3 flags (must be 0);
  - r4 the thread's thread-pointer value.
- **Out:** r0 handle.
- **The new thread:** starts in USR mode, IRQs on, FPSCR 0. Its lr returns into `MWC_ThreadExit`. At most 63 live threads system-wide.
- **The task:** this belongs to the task paged in at the call. MWC captures its application space and chains onto its exit handler (see Task end).

**MWC_ThreadExit** (r0 result): ends the calling aux thread. Returning from
the entry function does the same with the returned r0.

**MWC_FutexWait**
- **In:** r0 address of an aligned word in the task's memory, r1 expected value, r2/r3 absolute deadline in counter ticks (low, high), or 0/0 for none.
- **What it does:** if the word still equals r1 (checked under MWC's lock, so a wake can't be lost), the thread sleeps until woken or the deadline.
- **Out (r0):**
  - 0: woken by `MWC_FutexWake`;
  - 1: the value differed;
  - 2: called on core 0, so it didn't sleep (spin or yield there);
  - 3: the address isn't readable;
  - 4: the deadline passed (also returned at once if it had already passed).
- **Timing:** deadlines are noticed within about 1.2 ms. Spurious wake-ups aren't promised away: re-check your condition.

**MWC_FutexWake** (r0 address, r1 count; &7FFFFFFF = all) → r0 threads
woken. Works from core 0 and aux threads.

**MWC_Yield**: an aux thread goes to the back of the run queue.

**MWC_ThreadInfo** (r0 handle)
- **Out:**
  - r0 state;
  - r1 result;
  - r2 fault kind;
  - r3 FSR, r4 FAR, r5 fault pc;
  - r6 time slices, r7 moves between cores;
  - r8 address of the thread's state word. A thread has ended only in states 3, 4 and 5: states 6 and 7 (a forwarded SWI) are still running.
- **The state word:** readable from aux threads. It's woken (all waiters) when the thread ends, so join can `MWC_FutexWait` on it while state < 3.

**MWC_ThreadFree** (r0 handle): frees a thread in state 3, 4 or 5. An error
otherwise.

**MWC_Kill** (r0 = handle, 0 = every thread of this task, -1 = every thread)
→ r0 threads stopped. Returns once none of them is on a core. Killed threads
end in state 4. Nothing of theirs runs again: no cleanup handlers, so cancel
cooperatively first.

**MWC_Park** (core 0) → r0 0 when every aux thread of this task is off the
cores (1 if one didn't stop within about 125 ms). They stay held until
**MWC_Resume**. Use around `system()` and `vfork()`.

**MWC_TaskExit** (core 0): kills and frees every thread of this task. MWC
then forgets the task, putting back the exit handler it chained onto. Call it
before `exec` and at exit.

**MWC_Refresh** (core 0): the task's application space changed in a way MWC
didn't see. MWC re-captures it. Slot changes through `Wimp_SlotSize` or OS
memory moves are seen anyway.

**MWC_SetFaultWord** (r0 = address of a word in this task's memory, 0 =
none): when an aux thread of this task faults, MWC writes its handle there.
The write is made on the worker, as the thread. Read it from core 0 (for
example in the ticker), clear it, and look at `MWC_ThreadInfo` for every
thread in state 5 (more than one may have faulted).

**MWC_ReadCounter** → r0/r1 the counter (CNTVCT) as the aux threads read it.
Pair it with your own clock to map counter ticks to your monotonic time.

## Thread states and fault kinds
States:
- 0 queued
- 1 running
- 2 futex wait
- 3 finished
- 4 killed
- 5 faulted
- 6 waiting for core 0 (a SWI)
- 7 core 0 running its SWI

Fault kinds:
- 1 undefined instruction
- 3 prefetch abort
- 4 data abort
- 6 SWI from Thumb code

## Rules for aux threads
- **Memory:** every page an aux thread touches must already be mapped: commit stacks and lazily mapped areas on core 0 first. A fault stops the thread (state 5, fault word), never the core or the task.
- **SWIs:** any SWI other than offsets 2–5 runs on core 0, in the task's turn, while the thread waits off its core.
  - A SWI called through `OS_CallASWIR12` (number in r12) or `OS_CallASWI` (number in r10) is treated as that SWI, so MWC's offsets 2–5 called that way also run on the worker. 0.01 forwarded `OS_CallASWIR12` itself, which made core 0 call itself for ever: fixed in 0.02.
  - Use X SWIs: a non-X error comes back with V set and isn't raised.
  - SWIs that need the caller's mode, a callback, or user-mode code of the task (Wimp_Poll, OS_Exit, OS_CallBack handlers) mustn't be called from aux threads.
- **Thumb:** SVC from Thumb code faults the thread (kind 6). Call SWIs from ARM code.
- **Thread pointer:** in the register `MWC_Info` r6 names, set from `MWC_ThreadCreate` r4 before the thread's first instruction.
  - MWC never writes TPIDRURO or TPIDRURW on core 0, so both read 0 there.
  - On the workers both are per thread: TPIDRURO is the thread pointer, and TPIDRURW (user-writable) is saved and restored with the thread's context. It starts at 0.
- **VFP:** each aux thread has its own VFP/NEON context. Aux threads never move to core 0, nor core-0 threads to workers.
- **The counter:** user mode on the worker cores may read the counter (CNTVCT, CNTPCT). Core 0 and the workers see the same count.
- **Preemption:** a 1 ms slice per core. Threads prefer the core they last ran on.

## Task end
- **The safety net:** MWC chains onto the task's exit handler when it makes the task's first thread. A program that exits without `MWC_TaskExit` still stops its threads first.
  - **It can be undone:** a client that switches environment handlers itself (UnixLib's `__env_riscos`/`__env_unixlib`) can install its own over MWC's.
  - **MWC_Resume and MWC_Refresh chain again** when MWC's handler is no longer the current one. So resume after re-installing your handlers.
- **Putting the handler back:** `MWC_TaskExit` puts back the handler MWC chained onto *only if MWC's handler is still the current one*. Otherwise the current handler is left alone. Call `MWC_TaskExit` before switching handlers back for exit or `exec`.
- **Other ways a task ends:** Service_WimpCloseDown and Service_NewApplication end the task's threads too, unless the task is parked (`MWC_Park`). A parked task's threads are its own to manage.
- **Unloading MWC:** RMKill MWC refuses while a task with threads is alive.

## Errors
The error block is a placeholder (&81A500 +):
- 7 no application
- 8 no such thread
- 9 hasn't finished
- 10 too many threads
- 11 aux only
- 15 unknown SWI
- 16 a core didn't stop
- 17 not from one of the task's own threads
- 18 in use
- 19 not initialised

Test on V set, not on these numbers.
