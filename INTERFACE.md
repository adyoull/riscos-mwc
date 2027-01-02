# MWC interface, level 17 (MWC 1.35, 30 Dec 2026)

The contract between MWC and its clients (UnixLib first). It is the same for every build: the Pi 4 (`MWC`), Cortex-A9 / i.MX6 (`MWC-A9`) and RISC OS on Linux (`rol/MWC`). `!Boot.Resources.!Cores` holds all three, as `Modules.Pi4`, `Modules.iMX6` and `Modules.Linux`, and its `LoadMWC` loads the one that fits (1.16). Level 1 was frozen on 1 Dec 2026. Every addition since raised the interface level (`MWC_Info` r8), and nothing in a lower level has changed meaning, so a client written for level 1 needs no change on level 17. Check r8 before using anything a level added.

| Level | Since | Adds |
|---|---|---|
| 1 | 0.02 | threads, futexes, kill, park, task exit, fault word, the counter |
| 2 | 0.03 | `MWC_ReadStats`, `MWC_EnumThreads` (for monitors such as !Cores) |
| 3 | 0.04 | thread names and parents, time per core (`MWC_SetThreadName`, `MWC_ReadThread`) |
| 4 | 0.05 | core 0's time per Wimp task (`MWC_ReadCore0`) |
| 5 | 0.06 | `MWC_CacheOp`, `MWC_Core0Wait` |
| 6 | 0.08 | `MWC_ThreadSuspend`, `MWC_ThreadResume` |
| 7 | 0.09 | a forward word for the task's Wimp_Poll (`MWC_SetForwardWord`) |
| 8 | 0.12 | forwarded SWIs served within a budget |
| 9 | 0.15 | slot growth seen at once; `MWC_CurrentCore` |
| 10 | 0.18 | the "serving" word (`MWC_Info` r9) |
| 11 | 0.33 | up to 255 live threads; idle workers sleep |
| 12 | 0.41 | user mode on core 0 may read the counter |
| 13 | 0.44 | SWIs that need no Wimp context served in any task's turn |
| 14 | 0.45 | faults handed to the faulting thread (`MWC_SetFaultEntry`, `MWC_ResumeContext`) |
| 15 | 0.47 | `MWC_ReadCounter` gives the rate in r2 and is answered on the worker |
| 16 | 1.17 | thread priority (`MWC_SetPriority`) |
| 17 | 1.20 | `MWC_CacheOp` 4: every core's L1 data cache |

Builds 1.05 to 1.16, 1.18, 1.19, 1.21, 1.22, 1.24, 1.27 and 1.35 changed no interface (1.17 added level 16, 1.20 level 17): see "Behaviour since 1.05" at the end.

## SWI numbers
SWIs are fixed by **offset** in MWC's chunk. The chunk is
&5B140 (allocated by ROOL on 17 Dec 2026; builds up to 100 used the placeholder &5E700). Use the names (`OS_SWINumberFromString`, or `SYS
"MWC_..."`), or `MWC_Info`'s r7 + offset. **Don't hard-code the chunk.** In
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
| 14 | MWC_ReadCounter | anywhere (aux: on the worker itself, level 15) |
| 15 | MWC_ReadStats (level 2) | core 0 |
| 16 | MWC_EnumThreads (level 2) | core 0 |
| 17 | MWC_SetThreadName (level 3) | core 0; aux (goes through core 0) |
| 18 | MWC_ReadThread (level 3) | core 0 |
| 19 | MWC_ReadCore0 (level 4) | core 0 |
| 20 | MWC_CacheOp (level 5; r0 = 4: level 17) | core 0; aux (on the worker itself; not r0 = 4) |
| 21 | MWC_Core0Wait (level 5) | core 0 only (aux: an error) |
| 22 | MWC_ThreadSuspend (level 6) | core 0; aux (goes through core 0) |
| 23 | MWC_ThreadResume (level 6) | core 0; aux (goes through core 0) |
| 24 | MWC_SetForwardWord (level 7) | core 0 |
| 25 | MWC_CurrentCore (level 9) | core 0; aux (on the worker itself) |
| 26 | MWC_SetFaultEntry (level 14) | core 0 |
| 27 | MWC_ResumeContext (level 14) | aux only (on the worker itself) |
| 28 | MWC_SetPriority (level 16) | core 0; aux (goes through core 0) |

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
**MWC_Info** → r0 module version × 100 (1 = 0.01 ... 47 = 0.47; from build 105 the version is the build, so 135 = 1.35), r1 worker cores, r2 counter
frequency (Hz), r3/r4 the counter at MWC's start (low, high), r5
`OS_ReadMonotonicTime` at the same moment (cs), r6 the thread-pointer
register (0 = TPIDRURO; 1 = TPIDRURW, reserved for RISC OS on Linux), r7 SWI
chunk base, r8 interface level (17 from 1.20; the table above says which version brought each), r9 the serving word's address (level 10).
r2 is the rate the counter runs at on every build (54 MHz on a Pi 4; the A9 build's EPIT2 rate, whose CNTVCT reads MWC answers itself from build 69). Level 15 reserves r2 = 0 to mean "user mode can't read the counter: use `MWC_ReadCounter`"; no current build returns 0.

**MWC_ThreadCreate**
- **In:**
  - r0 entry address (bit 0 set: Thumb);
  - r1 argument (the thread's r0);
  - r2 initial sp (8-byte aligned, top of a stack that is **already mapped**: commit it first);
  - r3 flags: 0 in level 1. From level 3: bit 0, r5 is the parent tag; bit 1, r6 points to the thread's name (see Level 3). Other bits must be 0;
  - r4 the thread's thread-pointer value.
- **Out:** r0 handle.
- **The new thread:** starts in USR mode, IRQs on, FPSCR 0. Its lr returns into `MWC_ThreadExit`. At most 255 live threads system-wide (level 11; 63 before).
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

**MWC_ReadCounter** → r0/r1 the counter (CNTVCT) as the aux threads read it; from level 15, r2 its rate (Hz). From level 15 an aux thread's call is answered on its own worker, without core 0.
Pair it with your own clock to map counter ticks to your monotonic time.

## Level 2: statistics (MWC 0.03)
Check `MWC_Info` r8 ≥ 2 before calling these. Both are read-only and take no
lock, so a figure may be a moment out of step with another; neither changes
anything.

**MWC_ReadStats**
- **In:** r0 buffer, r1 its size in bytes.
- **Out:** r0 the size needed, 80 + 32 × worker cores. The buffer is filled only when it's big enough; otherwise it's untouched.
- **Header words:**
  - 0 interface level;
  - 1 worker cores;
  - 2 counter frequency (Hz);
  - 3/4 the counter now (low, high);
  - 5 live threads;
  - 6 threads created;
  - 7 finished, 8 killed, 9 faulted;
  - 10 futex sleeps, 11 futex wakes, 12 futex timeouts;
  - 13 SWIs sent to core 0, 14 SWIs served on core 0;
  - 15 tasks with threads;
  - 16–19 reserved (0).
- **Counts:** all counts are since MWC loaded and wrap at 2^32.
- **Per worker core:** 8 words each, from byte 80, core 1 first:
  - 0 flags: bit 0, running a thread; bit 1, the core is stopped (a core fault);
  - 1 the thread on it (0: none);
  - 2/3 its busy time (counter ticks, low, high): the time it has spent running threads;
  - 4 threads run;
  - 5 timer ticks;
  - 6 SWIs it sent to core 0;
  - 7 thread faults.
- **Load:** a core's load over an interval is the change in its busy time divided by the change in the counter. Core 0's load isn't measured.

**MWC_EnumThreads**
- **In:** r0 0 for the first thread, or the handle the previous call returned.
- **Out:**
  - r0 the next handle (0: no more);
  - r1 its task's identity;
  - r2 the task's Wimp handle (0: not a Wimp task);
  - r3 its state (see below);
  - r4 the core it last ran on (−1: not yet);
  - r5/r6 its time on a core (counter ticks, low, high);
  - r7 moves between cores;
  - r8 time slices.
- **What it lists:** every thread not yet freed, finished ones included.
- **Errors:** an r0 that's no longer a thread (it was freed between calls) is an error ("no such thread"); start again from 0.
- **Registers:** r1–r8 are outputs, so they're changed even at the end of the list.
- **Task names:** `TaskManager_TaskNameFromHandle` on r2 names the task.

## Level 3: names, parents and time per core (MWC 0.04)
Check `MWC_Info` r8 ≥ 3. A level-1 client that passes r3 = 0 is unaffected.

**What MWC records for each thread:**
- **Its parent:** the aux thread that called `MWC_ThreadCreate`, or 0 if it was made on core 0. MWC knows this itself.
- **Its parent tag:** the creator's identity on core 0, which only the client knows (UnixLib: the creating thread's `pthread_t`). Pass it with `MWC_ThreadCreate` r3 bit 0 and r5. 0 means none.
- **Its name:** up to 15 characters, as `pthread_setname_np`. Pass it with r3 bit 1 and r6 (ended by any control character), or set it later with `MWC_SetThreadName`.
- **When it was made:** the counter.
- **Its time on each worker core:** the counter ticks it ran there. Their sum is its time on a core.

**MWC_SetThreadName** (r0 handle, or 0 for the calling aux thread; r1 the name, or 0 for none): copies at most 15 characters.

**MWC_ReadThread**
- **In:** r0 handle, r1 buffer, r2 its size.
- **Out:** r0 the size needed, 80 + 8 × worker cores. The buffer is filled only if it's big enough.
- **Words:**
  - 0 handle;
  - 1 task identity;
  - 2 Wimp handle;
  - 3 state;
  - 4 last core (−1: not yet run);
  - 5 parent;
  - 6 parent tag;
  - 7 thread pointer;
  - 8/9 time on a core;
  - 10/11 counter when made;
  - 12 moves;
  - 13 slices;
  - 14 result;
  - 15 fault kind;
  - 16–19 the name (NUL-terminated);
  - from byte 80, the time on each worker core (two words each, core 1 first).

## Level 4: core 0's time per Wimp task (MWC 0.05)
MWC registers a Wimp pre-filter and post-filter (FilterManager) for all tasks.
- **Measured:** the time from a task getting control back from `Wimp_Poll` (the post-filter) to its next `Wimp_Poll` (the pre-filter) is that task's.
- **What's counted to the task:** interrupts and callbacks in between are counted to it.
- **Everything else:** the Wimp's time and idle.
- **When a task ends** (Service_WimpCloseDown), its entry is forgotten.
- **Single-tasking programs:** one that never polls is counted to the task that started it.

**MWC_ReadCore0**
- **In:** r0 buffer, r1 size.
- **Out:** r0 the size needed, 32 + 16 per entry (64 entries at most). The buffer is filled only if it's big enough.
- **Header words:**
  - 0 entries;
  - 1 the task on core 0 now (0: the Wimp);
  - 2/3 the counter now;
  - 4/5 the Wimp's time and idle time;
  - 6/7 when the current turn began. Add now minus this to the current task, or to the Wimp's and idle time.
- **From byte 32,** for each task: handle, time (low, high) and polls.
- **Handles:** the filters' handle may be only the low half of the Wimp task handle, so compare the low 16 bits.
- **Without the FilterManager:** 0 entries.

## Level 5: cache maintenance on any core, and a core-0 wait (MWC 0.06)
**MWC_CacheOp** (for FFmpeg and ReelHWAccel: preparing the HEVC block's frames on a worker)
- **In:**
  - r0 = 0 clean and invalidate (DCCIMVAC), 1 clean (DCCMVAC), 2 invalidate (DCIMVAC), all to the point of coherency;
  - r1 = start, r2 = end (exclusive), at most 256 MB.
- **Out:** registers kept, V clear.
- **Where it runs:** on the calling core. From an aux thread that's the worker itself, with no trip to core 0. Memory is Shareable on a multicore chip and every worker has SMPEN set, so the operation reaches every core's caches.
- **Checks:** each page is checked first (ATS1CUR, or ATS1CUW for 2), so a range USR can't read (or write, for 2) gives error 21, not an abort. A bad op or a range over 256 MB gives error 20.
- **Invalidate:** a partial line at either end is cleaned and invalidated, so nothing outside the range is lost. On the Pi 4 (Cortex-A72) the hardware turns an invalidate of Shareable memory into a clean and invalidate anyway: the test saw core 0's own unwritten data survive a worker's invalidate. So never let the CPU write a buffer while a device owns it.
- **On a worker it can be interrupted.** It stops at a page boundary when an interrupt is waiting (its timer, or core 0 parking the workers), takes it in USR mode, and then carries on where it stopped (kept in the thread's control block). A long range doesn't hold the core.
- **Speed (Pi 4):** about 430 µs for 8 MB, on core 0 or a worker.

**MWC_Core0Wait** (for UnixLib: core 0 sleeps instead of spinning while its threads wait for aux threads)
- **In:**
  - r0 = the address of a word in the task's memory (word-aligned);
  - r1 = the expected value;
  - r2/r3 = an absolute deadline in counter ticks (`MWC_ReadCounter`), or 0/0 for none.
- **Out:** r0 =
  - 0 woken: an aux thread called `MWC_FutexWake` on that address;
  - 1 the word wasn't r1;
  - 3 another interrupt came: look again;
  - 4 the deadline had passed.

  r1–r3 are kept.
- **How it waits:** with IRQs masked it publishes the address, checks the word, and does WFI (which still wakes on a pending interrupt). It then unmasks, so that interrupt is taken normally through the OS, and returns.
  - Every interrupt ends the wait, so callbacks, the OS's ticker and SWIs forwarded by this task's threads all go on.
  - The centisecond ticker means a wait never lasts much more than 10 ms.
- **Waking:** an aux thread's `MWC_FutexWake` does a `dmb`, then compares its address with the published one and, if they match, rings core 0's doorbell. Store to the word **before** calling FutexWake.
  - FutexWake's return counts aux threads only.
  - A thread of another task waking the same logical address can end the wait early. That's harmless; re-check.
- **From an aux thread:** error 22. It's never forwarded, because that would hold core 0.
- **Tested** (`MWCTest3`):
  - the word differing (1);
  - a passed deadline (4);
  - a 20 ms deadline (4 after 22 ms, over 10 calls ended by interrupts);
  - ten wakes from a worker (all 0, with no stray interrupts);
  - the error from an aux thread.

## Level 6: suspending an aux thread (MWC 0.08)
For JavaScriptCore's garbage collector (Strada), through UnixLib's `pthread_suspend_thread`, `pthread_get_thread_registers` and `pthread_resume_thread`.

**MWC_ThreadSuspend**
- **In:** r0 = handle; r1 = flags. Bit 0 clear takes a suspend count. Bit 0 set only looks again and takes no count.
- **Out:** r0 = the address of the thread's saved user context once it's off every core, or **0 if not yet**. V set: no such thread (8), ended (23), or the caller itself (24).
- **Not yet** means it's running (from 1.24 its core is told to stop it at once, which takes about 2 µs; before, it ran on to its next 1 ms tick) or core 0 is serving a SWI for it. In that case, yield or return to USR, so core 0's callback can serve the SWI, then call again with r1 bit 0 set.
- **Where it stops:**
  - **queued:** taken off the queue at once;
  - **in a futex wait:** stopped at once, and stays in its wait. If it's woken or times out while suspended, it's parked instead of queued. The saved pc is just after its `MWC_FutexWait`;
  - **yielding or preempted:** parked when it's requeued;
  - **in a forwarded SWI:** parked when core 0 has served the SWI.
- **The context block** (valid until resumed): words 0–12 r0–r12, 13 sp, 14 lr, 15 pc, 16 CPSR, 17 FPSCR, then D0–D31 from byte 80.
- **Suspends nest.**

**MWC_ThreadResume**
- **In:** r0 = handle.
- **What it does:** undoes one suspend. At zero, a parked thread goes back on the queue. One still in its futex wait stays there.

**Also:**
- **State 8 = suspended** (in `MWC_ThreadInfo`, `MWC_EnumThreads` and `MWC_ReadThread`).
- **Killing** a suspended thread works.

**Tested** (`MWCTest4`, all pass):
- a spinning thread stopped within about 0.3 ms;
- nested suspends;
- a futex waiter woken while suspended (parked, then run on resume);
- a thread making forwarded SWIs;
- a kill while suspended;
- the error for an ended thread.

**Also in 0.08:** the time core 0 spends in WFI in `MWC_Core0Wait` counts as idle in `MWC_ReadCore0`, not as the task's turn. So !Cores shows a program that sleeps in UnixLib rc11 as idle.
- **Checked with ffmpeg:** AV1 1080p decode, rc8 against rc11, showed core 0 at 85% against 7%, at the same speed.

**Known limit:** a worker thread that makes SWIs without pause, hundreds of thousands a second, can keep core 0 in MWC's serving callback almost all the time. The program's own core-0 code then barely runs. This was seen in a stress test, not in real programs. A fair-share limit in that callback is to do.

## Level 7: a forward word for Wimp_Poll (MWC 0.09)
For a task whose work runs on aux threads, such as Strada's stage 2, where the first thread is a core-0 pump in Wimp_Poll. Those threads' SWIs are served only in the task's turn, so the task should get its turn soon after one is forwarded.

**MWC_SetForwardWord**
- **In:** r0 = the address of a word in the RMA, or 0 to stop. The word must be one the OS can write in any task: word-aligned, outside application space, and passing a privileged write check. Otherwise error 25.
- **What MWC does:** whenever one of this task's aux threads forwards a SWI to core 0, or faults, the worker stores 1 in the word (then a `dmb`) before ringing core 0's doorbell.
- **The task's side:** pass the word to `Wimp_Poll` as its poll word (mask bit 22, and bit 23 for fast poll words if you want priority). Clear it after each return, then let the threads run, which serves the queued SWIs.
- **Tested** (`MWCTest5`, all pass):
  - an application-space address is refused (error 25);
  - with an aux thread making SWIs, the word was set every time it was cleared (20 of 20);
  - with no threads it stays 0;
  - after `MWC_SetForwardWord 0` it isn't touched.

## Level 8: forwarded SWIs are served within a budget (MWC 0.12)
No new SWI. From level 8, core 0 spends at most about 40% of each 10 ms serving the SWIs aux threads forward. The rest is left for the task's own core-0 code (its pump, its Wimp_Poll) and for other tasks. When the budget is used up, waiting SWIs are served from the next centisecond tick.
- A client that relies on core 0 always getting back to its own code (Strada's stage 2) should require level 8.
- A SWI-heavy aux thread is slower than before: about 61,000 trivial SWIs a second instead of about 350,000. Batch I/O into fewer, larger SWIs.
- `*MWCInfo`: "serving paused at the limit N".

## Level 9: slot growth seen at once; MWC_CurrentCore (MWC 0.15)
**Slot growth.** Each task's aux threads run on a private copy of its application-space tables, captured when the slot last changed. Up to 0.14 a new capture was made only at the end of the callback that served forwarded SWIs, so an aux thread that grew the slot itself (UnixLib's `malloc` → SUL → `Wimp_SlotSize`) could touch the new memory before it, and faulted (FSR &807). From level 9:
- after serving a forwarded `Wimp_SlotSize`, `OS_ChangeEnvironment` or `OS_ChangeDynamicArea`, MWC re-captures the tables (if the slot changed) *before* the thread runs again;
- a translation fault (section or page) by an aux thread in application space is first sent to core 0 like a SWI: in the task's turn MWC re-captures if the slot has changed, and the thread retries the instruction. A second fault at the same address with no SWI in between is a real fault (state 5, as before). This covers a slot grown on core 0 (by the task's own code) while aux threads run.
- `MWC_Refresh` from an aux thread (UnixLib rc19 calls it after growing the slot) still works; with level 9 it isn't needed.
- `*MWCInfo`: "after a slot SWI N; faults retried N (N refreshed)".

**MWC_CurrentCore** (SWI 25) → r0 the core the caller runs on (0 = core 0, 1–3 a worker), r1 its MWC thread handle (0 on core 0). From an aux thread it's answered on the worker, without a trip to core 0, so it's cheap enough to ask before each wait. Reading the thread register (`MWC_Info` r6) also tells a worker from core 0, but only for threads made with a non-zero thread pointer.

## Forwarded-SWI wait times (MWC 0.16)
No interface change. `*MWCInfo` shows how long forwarded SWIs waited for core 0 (count, average, longest, and under 10 µs / 100 µs / 1 ms / 10 ms / longer), how long core 0 ran them, and where core 0 was when each doorbell rang (user mode with IRQs on, or elsewhere). Counts are since MWC was loaded: compare two `*MWCInfo`s to measure a run.

## MWC_Core0Wait and pending callbacks (MWC 0.17)
From 0.17, `MWC_Core0Wait` doesn't sleep while a forwarded SWI's callback is pending (its doorbell came while core 0 was in a SWI or handler that returned to user mode without running callbacks): it returns r0 = 3 at once, and the callback runs as the SWI returns. Callers already treat 3 as "woken by an interrupt: look again".

## Level 10: the "serving" word (MWC 0.18)
`MWC_Info` also returns **r9 = the address of the serving word** (level 10; check r8 >= 10 first). The word holds the handle of the aux thread whose forwarded SWI core 0 is running now, and 0 at all other times. MWC sets it just before calling the SWI and clears it just after, in its callback on core 0. Read it (no SWI) from code that can be entered from inside such a SWI, such as an UpCall handler, to tell "a forwarded SWI is being served" from "one of the task's own core-0 threads called this". The address stays the same while MWC is loaded; an RMLoad of MWC moves it, so read `MWC_Info` again after one.

## Serving inside V3DRender's GPU waits (MWC 0.19)
No interface change. MWC is on UpCallV: at V3DRender's marked `OS_UpCall 6` (r2 = &52443356, V3DRender 0.56+) it serves the paged-in task's forwarded SWIs until the poll word is set or 2 cs pass, then passes the UpCall on unclaimed. A module that wants the same can make `OS_UpCall 6` with that mark only if it's safe for the task's own SWIs (its own included) to run at that point. From 0.20 a forwarded GPU wait that could block (V3DRender_Ioctl SYNCOBJ_WAIT or WAIT_BO with a timeout, or any RISC OS 'R' request) isn't served there: it waits for core 0's return to user mode. From 0.21 such a SYNCOBJ_WAIT or WAIT_BO is first tried there with its timeout set to 0 (then put back in its structure): if it's done, it's answered there; only if not (-ETIME) does it wait for the callback. From 0.23 the structure may be anywhere the task can read and write (not only the WimpSlot), and of the 'R' requests only the sync-file wait (with a timeout) and RESERVE are left for later. From 0.24 closes (GEM_CLOSE, SYNCOBJ_DESTROY, the sync-file close) and RISC3D/V3DRender SWIs other than the ioctl are never served there either.

## The core-0 watchdog (MWC 0.25)
No interface change. The `*MWCWatchdog [on [<seconds>] | off | test]` command is for hard locks. These are locks where core 0's interrupts stop and Ctrl+Break doesn't work.

With `on`, the worker cores watch core 0's ticker. MWC's OS_CallEvery word moves every 2 cs while interrupts run. If the word doesn't move for the given time (default 2 s, 1–60), one worker writes a record straight into the screen memory, as white text on dark red at the top left. The screen stays up in a lock, so the record can be photographed. It is drawn once per `on`.

The record has these lines:
- how long core 0 has been stopped;
- core 0's interrupted pc and mode at its last 4 ticks, newest first;
- what MWC was serving: the handle, the SWI and r1, whether it was inside a GPU wait, a pending callback, and a deferral;
- the Wimp task core 0 was last given to, the scheduler lock and the forwarded-SWI queue;
- the last 8 SWIs served inside GPU waits, as SWI/r1, newest first.

`test` draws the record now, and turns the watchdog on if it was off. Use it to check the screen setup. `off` stops it, and so does RMKill or RMLoad of MWC. Without arguments, the command says whether the watchdog is on.

The screen's address and format are read at `on`, so do `on` again after a mode change. Only 16 and 32 bits per pixel are drawn. From 0.26 the record is drawn twice, at the top of the screen and near the bottom, and is redrawn every second while core 0 stays stopped. A 7th line shows each worker's thread and how long since that worker last looked. From 0.27 three more lines: the IRQ stack's last frame as it is when drawn (a different pc than the last tick means core 0 took an IRQ after its ticks stopped), and up to 10 SWI calls found on core 0's SVC stack, as SWI:return address, outermost first. Each is checked: the word before the return address must be that SWI instruction. Lower ones may be left over from earlier calls. From 0.30 the title shows the draw number (if it stops rising, the workers stopped too), and three more lines: the GIC distributor's active and pending interrupts 32-255, and the top 20 words of core 0's IRQ stack. 0.25 could fire falsely: a race between workers gave a negative time, shown as 79536 ms. While the watchdog is on, idle workers wake about every 1.2 ms (the generic timer's event stream) to look. It is off by default.

## Other tasks' GPU waits, and freed tables (MWC 0.28)
No interface change.
- **`*MWCProbe [on | off | auto]`** (off by default; `auto`: on while V3DRender 0.59 or later is loaded. 0.31 made auto the default, but with V3DRender 0.59 it broke test16's unsignalled waits, so 0.32 is off by default again). When on, at each 2 cs tick a worker's forwarded V3DRender WAIT_BO or SYNCOBJ_WAIT is called once with timeout 0, whatever task is paged in, if all the memory it touches is at or above &20000000 (never the application slot). If the wait is done, the thread is answered at once; otherwise it waits for its task's turn as before. Needs V3DRender 0.59 if the program imports memory from its application slot.
- **Freed tables:** when a task ends, idle workers still using its private page table are moved back to the OS's table before the table is freed.

## Level 11: up to 255 live threads; idle workers sleep (MWC 0.33)
- **Level 11 means up to 255 live threads** across all tasks (63 before). `MWC_ThreadCreate` fails with "MWC: too many threads" beyond it. (0.33 returned the limit in `MWC_Info` r6 by mistake, which broke UnixLib: r6 is the thread-pointer register field and is 0 again from 0.34.)
- **No interface change otherwise.** Idle worker cores no longer wake every 1.2 ms on the timer's event stream unless a futex deadline is pending or the watchdog is on. They sleep until there's work (a SEV). Futex deadlines are kept as before (test19: 100 ms waits end after 100-101 ms).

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
- 8 suspended (level 6)

Only 3, 4 and 5 mean the thread has ended. 6, 7 and 8 are live: a test such as `state >= 3` is wrong.

Fault kinds:
- 1 undefined instruction
- 3 prefetch abort
- 4 data abort
- 6 SWI from Thumb code

## Rules for aux threads
- **Memory:** every page an aux thread touches must already be mapped: commit stacks and lazily mapped areas on core 0 first. A fault stops the thread (state 5, fault word), never the core or the task. The exception (level 9): memory the task's slot has gained since its tables were captured, which is picked up on the first fault.
- **SWIs:** most SWIs run on core 0 while the thread waits off its core: in the task's turn, or in any task's turn when the SWI needs no Wimp context (level 13).
  - **Answered on the worker itself:** MWC's offsets 2 (ThreadExit), 3–5 (futexes, Yield), 14 (ReadCounter, level 15), 20 (CacheOp), 25 (CurrentCore) and 27 (ResumeContext); `OS_SynchroniseCodeAreas` (0.38; by address for a range from 0.39; on native builds the whole form goes to core 0 from 1.24); `OS_ReadMonotonicTime` (1.07, from the kernel's own word when the kernel gives its address).
  - **Refused on a worker:** `MWC_Core0Wait` (error 22) and `Wimp_Poll`/`Wimp_PollIdle` (error 27, from 0.47): a Wimp task polls from core 0.
  - A SWI called through `OS_CallASWIR12` (number in r12) or `OS_CallASWI` (number in r10) is treated as that SWI, so MWC's offsets 2–5 called that way also run on the worker. 0.01 forwarded `OS_CallASWIR12` itself, which made core 0 call itself for ever: fixed in 0.02.
  - Use X SWIs: a non-X error comes back with V set and isn't raised.
  - SWIs that need the caller's mode, a callback, or user-mode code of the task (OS_Exit, OS_CallBack handlers) mustn't be called from aux threads.
- **Thumb:** SVC from Thumb code faults the thread (kind 6). Call SWIs from ARM code.
- **Thread pointer:** in the register `MWC_Info` r6 names, set from `MWC_ThreadCreate` r4 before the thread's first instruction.
  - Both read 0 on core 0: RISC OS doesn't use them, and MWC clears TPIDRURO there as it's loaded (the i.MX6 build, and from 1.36 the Pi's too).
  - On the workers both are per thread: TPIDRURO is the thread pointer, and TPIDRURW (user-writable) is saved and restored with the thread's context. It starts at 0.
- **VFP:** each aux thread has its own VFP/NEON context. Aux threads never move to core 0, nor core-0 threads to workers.
- **The counter:** user mode may read the counter with `MRRC p15, 1, Rt, Rt2, c14` (CNTVCT) on the worker cores, and on core 0 from level 12. Core 0 and the workers see the same count. On the A9 build (no generic timer) the read is an undefined instruction that MWC answers from EPIT2 (build 69); it costs a trap, so code that reads it in a hot loop is better off with `MWC_ReadCounter` on a worker or a coarser clock.
- **Preemption:** a 1 ms slice per core. Threads prefer the core they last ran on.

## Faults after the task has gone (MWC 0.10)
`*MWCInfo` keeps the last 3 thread faults, for any task, after the thread and its task have gone: handle, Wimp task, kind, pc, address, FSR, the thread's lr and sp, and how long ago. It also says which Wimp task has core 0 (since its Wimp_Poll returned) and which is paged in. Text only; no SWI.

## Where core 0 is (MWC 0.13)
`*MWCInfo` says which Wimp task core 0 was last given to, and how long ago, and whether that task has since called Wimp_CloseDown. While one task keeps core 0 for over a second, it also samples the interrupted pc every 2 cs, and shows the last 8 with their mode (0.14: SVC too; lr only for user mode). Text only; no SWI.

## Task end
- **The safety net:** MWC chains onto the task's exit handler when it makes the task's first thread. A program that exits without `MWC_TaskExit` still stops its threads first.
  - **It can be undone:** a client that switches environment handlers itself (UnixLib's `__env_riscos`/`__env_unixlib`) can install its own over MWC's.
  - **MWC_Resume and MWC_Refresh chain again** when MWC's handler is no longer the current one. So resume after re-installing your handlers.
- **Putting the handler back:** `MWC_TaskExit` puts back the handler MWC chained onto *only if MWC's handler is still the current one*. Otherwise the current handler is left alone. Call `MWC_TaskExit` before switching handlers back for exit or `exec`.
- **Other ways a task ends:** Service_WimpCloseDown and Service_NewApplication end the task's threads too, unless the task is parked (`MWC_Park`). A parked task's threads are its own to manage.
- **Unloading MWC:** RMKill MWC, or an RMLoad over it, is refused ("MWC is in use") while any task that has used MWC is still running, since its exit handler is in MWC's code (0.11; 0.10 and before allowed it, with a crash at that task's exit). Quit such tasks first.

## Level 13: SWIs that need no Wimp context are served in any task's turn (MWC 0.44)
- **What changes:** a forwarded SWI no longer always waits for its own task to be paged in on core 0.
- **It is served in whichever task's turn core 0 is in when both of these hold:**
  - it is one of RISC OS's own SWIs that doesn't depend on which task is paged in: OS_ReadMonotonicTime, OS_File, OS_Args, OS_BGet, OS_BPut, OS_GBPB, OS_Find, OS_ReadVarVal, OS_SetVarVal, OS_ReadMemMapInfo, OS_ReadSysInfo, OS_Word 14 (read the clock), OS_DynamicArea, OS_ChangeDynamicArea (not of application space, area -1), OS_FSControl 37 and Territory_*;
  - no register r0–r9 lies inside application space (&8000 up to 512 MB).
- **Otherwise it waits for its task's turn,** as before. A value that only looks like an address makes it wait; it never gives a wrong answer.
- **For programs:** pass buffers to SWIs from aux threads in memory outside application space (the RMA or a dynamic area) where that's easy, and those calls don't wait for the Wimp. UnixLib's heap, mmap blocks and thread stacks are already there.
- **Also in 0.44 (no interface change):** a page move whose pages are all outside application space, and none in MWC's own private tables, no longer scans every private table entry or makes the workers reload their tables. Instead core 0 drops those translations, instruction cache and branch predictors on every core with the broadcast operations. Workers are still held while the page is copied.
- **`*MWCInfo`** counts both: "page moves with no private table to patch", and "SWIs served in another task's turn".
- **RISC OS on Linux's MWC 0.44** does the same (level 13).

## Errors
The error block is &824400 + n (allocated by ROOL on 17 Dec 2026; builds up to 100 used the placeholder &81A500 + n):

| n | Meaning | n | Meaning |
|---|---|---|---|
| 0 | can't run beside the SMP module | 18 | in use: a task that used MWC is still running |
| 1 | needs more than one core | 19 | not initialised |
| 2 | no generic timer (use the A9 build on a Cortex-A9) | 20 | bad cache operation or range (level 5) |
| 3 | needs short-descriptor page tables | 21 | memory the program can't read or write (level 5) |
| 4 | the worker cores run a different MWC | 22 | only for core 0 (level 5) |
| 5 | a worker core didn't start | 23 | the thread has ended (level 6) |
| 6 | unlucky memory layout: try again | 24 | a thread can't suspend itself (level 6) |
| 7 | no application | 25 | the forward word must be in the RMA (level 7) |
| 8 | no such thread | 26 | bad context block for ResumeContext (level 14) |
| 9 | that thread hasn't finished | 27 | Wimp_Poll from a worker thread (0.47) |
| 10 | too many threads | 28 | the A9 build on a CPU that isn't a Cortex-A9 |
| 11 | only for threads on worker cores | 29 | couldn't measure the timers |
| 12 | no doorbell device | 30 | `*MWCVoltage` is only for the i.MX6 |
| 13 | the application space is too big | 31 | an i.MX6 regulator is off or bypassed |
| 14 | the PiMWC gate programs used the cores | 32 | clock cap out of range (648–996 MHz) |
| 15 | unknown SWI | 33 | cap can't be turned off while threads live |
| 16 | a worker core didn't stop its threads | 34 | the ARM PLL didn't lock at the cap |
| 17 | a thread can't end its own task | 35 | a native build on RISC OS on Linux (1.16) |
| | | 36 | the A9 build on a Cortex-A9 that isn't an i.MX6 Quad, Dual, DualLite or Solo (1.16) |
| | | 37 | a priority must be -16 to 15 (level 16) |
| | | 38 | the Pi 4 build on a board that isn't a Raspberry Pi (1.19) |
| | | 39 | the Pi 4 build on a Pi 2, Pi 3 or Zero 2 (1.19) |
| | | 40 | this program's threads are stopped: RISC OS broke off while moving its memory (1.27) |
| | | 41 | the Pi build on a Pi 2 or 3 whose timer isn't running, or not at the rate it gives (1.36, test builds) |
| | | 64 | (Titanium test build) this build requires Titanium and a Cortex-A15 |
| | | 65 | (Titanium test build) Titanium core 0 is outside the coherent cluster |
| | | 66 | (Titanium test build) Titanium core 1 was already released (cold restart required) |
| | | 67 | (Titanium test build) Titanium hardware trial is not enabled (`MWC$TiTrial`) |
| | | 70 | (Titanium test build) CPU1 power controller unavailable or not ON |
| | | 71 | (Titanium test build) CPU1 shutdown started: use `*MWCReset` to retry |
| | | 72 to 75 | (Titanium test build) `*MWCReset` cancelled: core 1 didn't answer, wasn't active, its power control didn't latch, or it didn't power off |
| | | 76 | (Titanium test build) core 1 didn't start, or didn't stop again: switch off and on before a restart |
| | | 77 | (Titanium test build) MWC can't be removed or replaced while core 1 runs: switch off and on |

**The RISC OS on Linux build** uses the same block, but a few numbers mean something else there: 0 is "this build is for RISC OS on Linux" (no IXSupport), 16 "couldn't start a helper process", 19 "no memory for the shared block" and 25 "the thread's stack is in memory that can't be shared with threads".

Test on V set, not on these numbers.

## Level 14 (MWC 0.45): faults handed to the faulting thread

A task can ask for its threads' faults on worker cores to be handed to the thread itself, instead of ending the thread. This lets a JIT or GC resume after a fault (OpenJDK's null checks, guard pages).

- **MWC_SetFaultEntry (chunk + 26):** r0 = a user-mode routine in this task (bit 0 set: Thumb), or 0 for none (the default: the thread ends, as before). Per task.
- **A fault** (undefined instruction, prefetch abort or data abort) in a thread of that task on a worker:
  1. MWC writes a **fault block** on the thread's own stack, below its sp, 8-aligned, 344 bytes:
     - +0 kind (1 undefined, 3 prefetch abort, 4 data abort), +4 FSR, +8 FAR (the pc for an undefined instruction), +12 pc of the faulting instruction;
     - +16 r0-r15 (r15 = the faulting pc), +80 CPSR, +84 FPSCR, +88 D0-D31.
  2. The thread carries on at the routine, in USR mode: r0 = the block, r1 = the thread's handle, sp = the block, lr = 0. The other registers are undefined.
  - If the block can't be written (a bad sp), or the fault was a SWI from Thumb code, the thread ends as before.
  - A fault in the routine itself is handed to it again (nested), with a new block below the first.
- **MWC_ResumeContext (chunk + 27), worker threads only:** r0 = a fault block (changed or not). The thread goes on with its r0-r15, CPSR (flags, GE, IT and T only; always USR mode), FPSCR and D0-D31. Doesn't return. A block that can't be read: V set, error &82441A. From core 0: error &82440B.
- **`*MWCInfo`:** each core's "thread faults N (handed to the thread N)".
- **Faults on core 0** are RISC OS's, as before (UnixLib handles them).
- **RISC OS on Linux (ROL MWC 0.45)** does the same, from the helper's signal handler. One difference: ResumeContext can't restore the IT bits.

## Level 12 (MWC 0.41): user mode on core 0 may read the counter
Core 0 lets user mode read CNTVCT as the workers do, so one routine can read the time on any core. On the A9 build this works through MWC's emulation (build 69 on).

## Level 15 (MWC 0.47): the counter's rate, on the worker
- **`MWC_ReadCounter`** returns the counter in r0/r1 and its rate (Hz) in r2. On a worker it is answered there, with no trip to core 0 (build 61).
- **`MWC_Info` r2 = 0** is reserved to mean user mode can't read the counter. Every current build gives the rate.
- **RISC OS on Linux (ROL MWC 0.47 on)** does the same.

## Level 16 (MWC 1.17): thread priority
- **`MWC_SetPriority` (chunk + 28):** r0 = a thread handle, or 0 for the calling thread (from an aux thread only; 0 from core 0 is error 11). r1 = the new priority, -16 to 15, or &80000000 to read it without a change. Returns the old priority in r0. A handle that isn't a live thread: error 8. A priority out of range: error 37 (`&824425`).
- **0 is normal,** and every thread starts at 0. A new thread does not inherit its maker's priority: set it after `MWC_ThreadCreate`, or from the thread itself. `MWC_ReadThread` doesn't include it; read it with r1 = &80000000.
- **What it means (native builds):** when a worker picks its next thread, it takes the highest priority among the threads that are ready to run. A lower-priority thread that is passed over 16 times runs anyway, once, so nothing starves; it then waits its turn again. Threads of the same priority share as before. There is no priority inheritance: a high thread waiting on a futex held by a low one waits as long as the low one takes to run.
- **Measured (Pi 4, MWCTest47, 3 workers):** 9 busy threads, 3 each at +1, 0 and -1: +1 got 78% of the time, 0 and -1 11% each. Then 0 against -1 alone: 86% against 14%.
- **At once (1.18, native builds):** when a thread becomes ready and every worker is busy, a worker running a lower-priority thread is stopped for it, instead of at the end of its 1 ms slice.
- **RISC OS on Linux:** each thread is a Linux thread, so priority becomes its nice value, 4 nice steps a priority step (-1 is nice 4, -4 is nice 16, -5 or lower is nice 19). Linux shares time by weight, so it isn't strict: 0 against -1 gave 71% against 29% in QEMU. Above normal needs the right to lower nice (CAP_SYS_NICE or RLIMIT_NICE); without it the thread runs at normal, and the priority still reads back as set. Raising a lowered thread again needs the same right: from 1.18, without it the thread keeps its lower priority and reads back so (1.17 said 0 while it still ran slowly).
- **For UnixLib:** `pthread_setschedparam`, `pthread_attr_setschedparam` and `nice` can map onto this; the range is -16 to 15.

## Level 17 (MWC 1.20): every core's L1 data cache
- **`MWC_CacheOp` with r0 = 4:** cleans and invalidates the L1 data cache of every core, core 0's too, by set and way. r1 and r2 aren't used. On core 0 only, from any mode, with interrupts on or off. It's finished on return.
- **What it's for:** a driver that has a big buffer to give to a device, and cleans the whole cache instead of a range. RISC OS's own whole-cache clean (`OS_MMUControl` &80000001) does core 0's L1 and the L2, but not the other cores' L1s, so what a worker thread wrote could be missed. Call this first, then RISC OS's.
- **How:** every worker stops where it is, cleans its own cache, and waits until all have. Interrupts are off on core 0 meanwhile.
- **Errors:** 16 (&824410) if a worker doesn't answer within 5 ms or has stopped at a fault in MWC: clean by address instead. Before 1.24 a worker in the middle of a big code sync could be that slow; from 1.24 it stops for it at the next page. From a worker thread, and before level 17: the "bad operation" error.
- **RISC OS on Linux:** nothing to do, as its caches are coherent. It returns with no error.
- **Cost (MWCTest52):** 66 µs on the ARMX6 (207 when every worker is busy cleaning by address; the longest 378), and about 20 µs on a Pi 4. Cleaning a 1920 x 1080 frame by address takes about 7 ms there.

## Behaviour since 1.05 (no interface change)
These change what a client sees, not what it calls.
- **Version numbers (1.05):** the version is the build number. `MWC_Info` r0 = 135 for 1.35; `MWC$Version` is `1.35`, `MWC$Level` `17`.
- **On the worker (1.07):** `OS_ReadMonotonicTime` is read on the worker from the kernel's own word.
- **Page moves (1.08, 1.09):** when the OS moves a page (Service_PagesUnsafe/Safe), MWC cleans it out of every cache before the kernel copies it, so a thread's last writes move with it (1.08). From 1.09 only the threads of tasks whose tables map a moving page are held, and only for the move (about 20 µs on a Pi 4, 99 µs on the i.MX6); other tasks' threads never stop. A client needs no change. `*Set MWC$PageHold all` before loading MWC gives the old hold of every thread.
- **Clock (i.MX6, 1.05):** the CPU clock is capped while any MWC thread lives, at 852 MHz (948 from the 1.18 beta to 1.30) unless `MWC$ClockCap` says otherwise. The README, "The ARMX6's clock cap", says why.
- **Commands:** `*MWCKill <handle> | all` (all builds, ROL from 1.09); the rest are in the README.
- **The i.MX6's clock (1.10):** the A9 build makes the HAL's GPT keep counting in WAIT mode, so OS_ReadMonotonicTime and the time of day no longer lose the time the machine is idle.
- **The i.MX6's scheduling (1.11):** a worker's 1 ms slice is counted in the private timer's ticks at the CPU's current clock, which MWC reads from the CCM every 2 cs, so a slice stays 1 ms when the clock changes. Doorbells are written straight to the GIC's SGI register.
- **Page moves and thread exit (1.12):** finding the tasks a page move affects takes 36–47% less time (Pi 4 94 → 60 µs, i.MX6 463 → 245 µs per move). On the i.MX6, when a big slot's threads end, the L2 is cleaned by way, once, instead of line by line. Neither changes what a client sees.
- **The i.MX6's L2 prefetch (1.15):** the A9 build turns on the L2C-310's data prefetch at load (`MWC$L2Prefetch off` to leave it off).
- **Which machine (1.16):** each build refuses to load on a machine that isn't its own: the native builds on RISC OS on Linux (error 35), the A9 build on a Cortex-A9 that isn't an i.MX6 Quad, Dual, DualLite or Solo (error 36), and the RISC OS on Linux build without IXSupport. `LoadMWC`, in `!Boot.Resources.!Cores`, tries them in turn.
- **Forwarded SWIs keep their flags (1.18):** a SWI made on a worker gets the caller's flags, and the C flag it returns comes back (OS_BGet's end of file, OS_ReadC's Escape). Before, C came back wrong.
- **File SWIs while USB waits (1.18, native builds):** while USBDriver waits inside its own callback (a device coming or going), OS_File, OS_Args, OS_BGet, OS_BPut, OS_GBPB, OS_Find, OS_FSControl, OS_CLI and OS_Module from a worker stay queued until it's done, plus up to 10 ms. Other SWIs are served as ever.
- **Wake order (1.18, native builds):** `MWC_FutexWake` with a count of 1 to 4 wakes the highest priority first, and of those the one that has slept longest. On RISC OS on Linux the order is Linux's own: the longest asleep first.
- **OS_Exit, OS_ExitAndDie and OS_LeaveOS on a worker (RISC OS on Linux from 1.18, native builds from 1.19):** refused (error &824411); without the X bit, the thread ends, with result 0. Native builds before 1.19 passed them to core 0, where they ended whichever program it was running.
- **Long SWIs (1.19, native builds):** core 0 gives forwarded SWIs at most 40% of each 10 ms while it has other work. Before 1.19, SWIs longer than 10 ms, one after another (256 KB file reads, say), got round that, and core 0's own program had no time at all. Now core 0 has a rest after serving for that long: a quarter of the time served, 2.5 to 10 ms. The rest ends early when the same task comes back from Wimp_Poll twice within 0.3 ms, or a task calls `MWC_Core0Wait`. The RISC OS on Linux build has no limit.
- **Which Pi (1.19):** the Pi 4 build refuses to load on a Pi 2, Pi 3 or Zero 2 (error 39), and on a board that isn't a Raspberry Pi (error 38).
- **RISC OS on Linux, 1.18 on:** the same version and level as native (there was no 1.22). From 1.24 `OS_SynchroniseCodeAreas` without a range goes to core 0 there too, and `*RMKill MWC` under a live program is refused (error 18).
- **The i.MX6's L2 (1.20):** `MWC_CacheOp` 0 to 2 wait for an operation by way that is already running, RISC OS's whole-cache clean on core 0 for one, and do a page again if one began while they were on it. The L2C-310 mustn't be given a second operation meanwhile. No failure was seen before.
- **Late aborts (1.21, native builds):** the processor can report a refused memory access some time after it (an asynchronous external abort: FSR &406 or &1406, and the address means nothing). MWC's own code runs with these masked, so one that came while a core was idle or in MWC used to be taken by the next thread to start there, which ended for it. MWC now looks as a thread leaves a core, while the core is idle and before a thread starts, and takes it itself. `*MWCInfo` lists them by core, with the last thread there. One that arrives while a thread runs still ends that thread, or goes to its fault routine: its pc isn't the cause.
- **A failed SWI's error (1.29; the 1.35 beta):** the error block a forwarded SWI returns is the thread's own copy, unless the program passed that block in. It's good until the thread's fourth failed SWI after it, or until the thread is freed. Copy it to keep it longer or to give it to another thread. Before, it was RISC OS's or a module's own block, which core 0 could change at any time.
- **A fault's order (1.21):** the thread's state is 5 (`MWC_ThreadInfo`) before its handle is in the task's fault word and the forward word is set, and threads waiting on its state are woken after that. Before, the word came first, so a client that looked at once could find no fault.
- **`MWC_ThreadFree` (1.21):** a thread that has only just ended is freed once its worker has finished with it. On RISC OS on Linux it can wait up to 0.2 s after a fault, if the helper process was killed.
- **SWIs from Thumb code (RISC OS on Linux, 1.21):** the thread ends, and the task is now told, as on native builds.
- **Growing and shrinking a slot (1.22, native builds):** MWC reads the pages a slot gains from the kernel's list instead of touching each one, so a big slot that grows holds up the desktop far less. A slot can shrink, whether or not threads are running; on 1.21 and earlier that could end a program that had ever made a thread. A thread that uses memory the slot has lost still faults.
- **Futex wakes stay in their task (1.24, native builds):** below &20000000 every task has its own memory at the same addresses. `MWC_FutexWake` there now wakes only the caller's own task's threads (on core 0, those of the task that's paged in). Before, a thread of another task asleep at the same address could be woken instead, and the right one slept on. Above &20000000 memory is shared, and any task's sleepers are woken, as ever.
- **Suspend and kill (1.24, native builds):** `MWC_ThreadSuspend` and `MWC_Kill` of a running thread tell its core at once. `MWC_Kill` of one thread waits for that thread only; before, any other busy thread, in any program, made it wait 125 ms and give an error.
- **`MWC_CacheOp` and memory not used yet (1.24, native builds):** memory that belongs to the program but that core 0 hasn't touched since its last `Wimp_Poll`, or that the slot has only just gained, is accepted. Before, it could give error 21.
- **`OS_SynchroniseCodeAreas` on a worker (1.24, native builds):** a range stops for interrupts at a page boundary and carries on, as `MWC_CacheOp` does. The whole form (r0 bit 0 clear) now cleans every core's L1, through core 0. It takes about 16 µs on a Pi 4 and 65 µs on an ARMX6, up from 1.5 and 18, so give a range.
- **A page move that never ends (1.27, native builds):** Service_PagesSafe doesn't come if RISC OS aborts in the middle of a move. MWC then gives the move up 3 s after Service_PagesUnsafe, once core 0 has left the SWI that was making it, and the threads go on. Before, they were held until a restart. A task whose table may map one of the pages keeps its threads stopped until it's next paged in and has a new table; until then `MWC_ThreadCreate` and `MWC_Refresh` can give error 40. A Service_PagesSafe that comes late does no harm. RISC OS's own list of pages can't be trusted after such an abort: restart.
- **`MWC_CacheOp` over 256 MB (1.27, the i.MX6):** an invalidate on core 0 is refused before the L2 is touched, as the other operations were.
- **Memory another thread has just mapped (1.27, RISC OS on Linux):** a thread that touched it at that moment tries again, whatever access the memory allows. It ends as before if the access isn't allowed.
- **A page move (1.32 to 1.35, native builds):** MWC finds from a map whether any threaded program has the page, so a big program, or one whose slot has just grown, no longer makes every move slow. A client needs no change.
- **A program that ends without MWC's exit handler (1.30 to 1.35):** its threads end and its memory in MWC is given back when the next program starts, wherever it was started from, and even if RISC OS crashed inside a call it made for a thread. If that call was running in another program's turn, the thread it was for ends too.

---
Copyright (c) 2026 Andrew Youll. MIT licence (see [LICENSE](LICENSE)).
