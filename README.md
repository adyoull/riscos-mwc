# MWC 0.47: user-mode threads on the worker cores

MWC (MultiWorkerCores) runs programs' threads on the Raspberry Pi 4's cores 1–3 under the stock RISC OS 5 ROM, using modules only; core 0 keeps running RISC OS and the desktop. UnixLib (5.0.3.13 and later) puts a program's pthreads on the workers when the program opts in. A second build of the same module, interface and version runs under RISC OS on Linux (`rol/`).

- **Interface:** level 14 ([`INTERFACE.md`](INTERFACE.md)).
- **For application writers:** [`docs/APP-GUIDE.md`](docs/APP-GUIDE.md) and [`docs/DEVELOPER-GUIDE.md`](docs/DEVELOPER-GUIDE.md).
- **Status:** 0.47 is work in progress. 0.46c is the last build that was soaked on the Pi 4.

**Using MWC in a program:** see [`docs/DEVELOPER-GUIDE.md`](docs/DEVELOPER-GUIDE.md).

One relocatable module (`mwc.s`, GNU assembler), built from the PiMWC gate
prototypes. 0.01 has the native platform layer for the Raspberry Pi 4 only
(generic timer; timer PPIs numbered as the BCM2711 HAL numbers them).

**SWI chunk &5B140 (prefix MWC) and error block &824400 were allocated by ROOL on 17 Dec 2026** (builds up to 100 used the placeholders &5E700 and &81A500). ROOL also reserved the module name MWC, the app name Cores and the commands MWCInfo, MWCKill, MWCProbe and MWCWatchdog.

## Build
    arm-none-eabi-as -o mwc.o mwc.s
    arm-none-eabi-ld -T mwc.ld -o mwc.elf mwc.o
    arm-none-eabi-objcopy -O binary mwc.elf MWC,ffa

The test job: `test/` (`mjob.c` freestanding, `mhead.s`, `mjob.ld`; same
commands with arm-none-eabi-gcc -O2 -march=armv7-a -marm -ffreestanding
-nostdlib). `test/mwctest.bas` is MWCTest (number its lines for BASIC).

## What it does
- **Initialisation:** refuses beside the SMP module, after the gate programs
  (restart first), without the generic timer or with long descriptors.
  - **Starting the cores:** starts cores 1 to 3 through HAL_SMPStartup. Their code and data go in a worker block that stays in the RMA. `MWC$Workers` records it, so a reload (RMKill, RMLoad) uses the running cores again.
  - **Core 0:** claims core 0's doorbell, registers a Wimp post-filter, and turns lazy task swapping off.
- **Threads:** a control block each, with the whole user context, a TPIDRURO
  value and the private application-space table of its task.
  - **Scheduling:** one run queue and a 1 ms slice per core. A core takes a thread that last ran there first, then one whose own core is busy; a thread passed over 4 times goes anywhere.
  - **On the workers:** futex wait and wake, yield and thread exit run there.
  - **Other SWIs:** the thread comes off its core while core 0 runs the SWI (X form) in the task's turn. The doorbell or the post-filter asks for a callback, and the callback checks which task is paged in.
  - **Aborts and undefined instructions** stop only that thread (state 5), with kind, FSR, FAR and pc.
- **Tasks:** keyed by the physical page at &8000.
  - **Private tables:** each task's private table is re-captured when its slot changes (Service_MemoryMoved, or after core 0 runs one of its SWIs), with its threads held off the cores meanwhile.
  - **Service_PagesUnsafe/Safe:** hold every thread, then patch the tables.
  - **Ending:** MWC chains onto the task's exit handler when it first makes threads there, so a program that exits stops its threads first (the handler is put back by MWC_TaskExit). Service_WimpCloseDown and Service_NewApplication end a task's threads too, and MWC_TaskExit ends them on request. RMKill refuses while a task with threads is still alive.

## Reloading
A reload with the same worker build reuses the running cores. From build 2
on, a reload with a different build moves the cores to the new code with no
restart. This needs no threads running: the old block is held, the new one is
built, and each idle core jumps to the new image (`SC_MOVETO`, `wk_adopt`),
then the old block is freed. A build-1 block still needs a restart.

## Interface
Level 1 frozen. Level 8 (0.12) bounds the serving of forwarded SWIs (no new SWI). Level 2 (0.03) adds two read-only statistics SWIs; level 3 (0.04) adds thread names, parents and time per core; level 4 (0.05) adds core 0's time per Wimp task; level 5 (0.06) adds `MWC_CacheOp` and `MWC_Core0Wait`; level 6 (0.08) adds `MWC_ThreadSuspend` and `MWC_ThreadResume`; level 7 (0.09) adds `MWC_SetForwardWord`. See `INTERFACE.md` (the contract). The table below is a summary.

## SWIs (chunk base + n)
| n | Name | In | Out |
|---|---|---|---|
| 0 | MWC_Info | | r0 version (9), r1 worker cores, r2 timer Hz, r3/r4 CNTVCT anchor, r5 monotonic cs at the anchor, r6 thread-pointer register (0 = TPIDRURO), r7 chunk, r8 interface level (7) |
| 1 | MWC_ThreadCreate | r0 entry (bit 0 = Thumb), r1 argument, r2 stack top, r3 flags (bit 0: r5 parent tag; bit 1: r6 name), r4 thread pointer | r0 handle |
| 2 | MWC_ThreadExit | r0 result (worker only; returning from the entry does the same) | |
| 3 | MWC_FutexWait | r0 address, r1 value, r2/r3 deadline (CNTVCT, 0 = none) | r0 0 woken, 1 value differed, 3 unreadable, 4 deadline passed; on core 0: 2 |
| 4 | MWC_FutexWake | r0 address, r1 count | r0 woken |
| 5 | MWC_Yield | | |
| 6 | MWC_ThreadInfo | r0 handle | r0 state, r1 result, r2 fault kind, r3 FSR, r4 FAR, r5 fault pc, r6 slices, r7 moves, r8 address of the state word |
| 7 | MWC_ThreadFree | r0 handle (state 3-5) | |
| 8 | MWC_Kill | r0 handle, 0 (this task) or -1 (all) | r0 stopped |
| 9 | MWC_Park | | r0 0 when this task's threads are off the cores |
| 10 | MWC_Resume | | |
| 11 | MWC_TaskExit | | |
| 12 | MWC_Refresh | | (re-capture this task's table) |
| 13 | MWC_SetFaultWord | r0 word address (0 = none) | |
| 14 | MWC_ReadCounter | | r0/r1 CNTVCT |
| 15 | MWC_ReadStats | r0 buffer, r1 size | r0 bytes needed (80 + 32 per worker core); totals, then per core: flags, thread, busy ticks, runs, ticks, SWIs sent, faults |
| 16 | MWC_EnumThreads | r0 0 or previous handle | r0 next (0 = end), r1 task id, r2 Wimp handle, r3 state, r4 last core, r5/r6 time on a core (ticks), r7 moves, r8 slices |
| 17 | MWC_SetThreadName | r0 handle (0 = calling aux thread), r1 name (0 = none) | |
| 18 | MWC_ReadThread | r0 handle, r1 buffer, r2 size | r0 bytes needed (80 + 8 per worker core): task, state, parent, parent tag, name, time on each core, ... |
| 19 | MWC_ReadCore0 | r0 buffer, r1 size | r0 bytes needed (32 + 16 per task): core 0's time per Wimp task (from Wimp pre/post filters), the Wimp's and idle time |
| 20 | MWC_CacheOp | r0 0 clean+invalidate, 1 clean, 2 invalidate (to PoC); r1 start, r2 end | registers kept; done on the calling core (a worker too), reaches every core |
| 22 | MWC_ThreadSuspend | r0 handle, r1 flags (bit 0: look again only) | r0 saved context once off every core, or 0 (not yet) |
| 23 | MWC_ThreadResume | r0 handle | (undoes one suspend) |
| 24 | MWC_SetForwardWord | r0 an RMA word (0 = none) | (set non-zero when a thread forwards a SWI or faults: a Wimp_Poll poll word) |
| 21 | MWC_Core0Wait | r0 word address, r1 expected, r2/r3 deadline (0 = none); core 0 only | r0 0 woken by an aux FutexWake on it, 1 differed, 3 another interrupt, 4 deadline |

States: 0 queued, 1 running, 2 futex wait, 3 finished, 4 killed, 5 faulted,
6 waiting for core 0, 7 core 0 running its SWI. Fault kinds: 1 undefined,
3 prefetch abort, 4 data abort, 6 SWI from Thumb.

Commands: `*MWCInfo`, `*MWCKill <handle>|all`.

## Known limits (0.01)
- Pi 4 only (timer PPI numbering); i.MX6/OMAP and Pi 2/3 need their timers.
- At most 63 live threads; one run queue of 64.
- A non-X SWI from a thread comes back with V set rather than raising the
  error. SWIs from Thumb code stop the thread.
- The OS's TLB maintenance does reach the workers: on a multicore chip the
  5.31 kernel uses its ARMv7MP ARMops (TLBIMVAAIS, inner shareable), so
  dynamic-area changes on core 0 are seen. Application space is MWC's own
  copy and is handled by re-capture.
- Service_PagesSafe's lists are (page number, logical, physical), 12 bytes
  each (checked in the 5.31 kernel source and on the Pi). MWC converts the
  page numbers itself. Pages above 4 GB (Service_PagesSafe64 only) are
  ignored: short-descriptor tables can't map them anyway.
- Idle cores wake about 6,000 times a second each (830 of them from the
  1.2 ms event stream for futex deadlines), and only look at the queue
  without the lock. WFI with a per-core doorbell would end that.
- Translation faults stop the thread (state 5). Forwarding them to core 0
  for mapping is planned (see the 1 Dec reply to UnixLib).
- CNTVCT on core 0 vs the workers: the workers' CNTVOFF is set to 0; core 0's
  is assumed 0 too.

## Scheduler fix (0.04, worker build 10)
Found by FFmpeg's AV1 decode on 1 Dec.
- **The bug:** a core's idle loop only looked at the run queue again if something new had been pushed or released since its last look. A core that took one thread and left another queued for itself could therefore go idle after the first blocked, and never take the second. That froze the program with all three cores idle; UnixLib reported that core 0 was still waiting for the big lock.
- **The fix:**
  - a core always looks once on entering its idle loop;
  - when a core takes a thread and more are left queued, `SC_REL` is bumped (with an SEV), so the others look again and can take threads whose own core is now busy.

## Time accounting (0.03)
Each worker stamps the counter when it starts a thread (`D2_RUNST`), and adds the time to the thread (`T_TIME`) and to the core's busy total (`D2_BUSY`) when the thread comes off (save, exit, kill).

## !Cores 0.5
`cores/!Cores` is a desktop system monitor (BASIC, `cores/runimage.bas`). It looks like RISC OS: a grey window, bevelled tab buttons, group boxes, white wells, Homerton text and Task Manager-style bars. Its layout follows the Linux System Monitor and RISC3D's stats panel. It uses the level 4 SWIs: with MWC 0.04 it has no core 0 data, and with 0.03 no parents or names either. It has an iconbar icon: click to open it; Menu → Quit.
- **Core 0:** a line in the history graph; a card with its load, how much of the desktop is idle, and its busiest tasks in the last second.
- **Tasks tab:** every Wimp task (TaskManager's list), with its application slot, its CPU on core 0 and on the workers, its threads, its time on each, and polls a second. Busiest first, then the most memory.
- **Memory (0.4):**
  - a group on the Resources tab: one bar split into applications, RMA, other dynamic areas, system and other, and free, with the sizes and the total;
  - a Memory tab listing every dynamic area, largest first, with its number, size and maximum.
  - The sources: `OS_Memory 8` (RAM), `OS_ReadDynamicArea 6` (the free pool), `TaskManager_EnumerateTasks` and `OS_DynamicArea 2/3`.
- **Compact (0.5):** the window opens about 600×500 pixels (0.4 was about 890×925). It uses 10-point Homerton and 9-point Corpus, two core cards to a row with shorter sparklines, and tighter tables. A 3.6 MB WimpSlot is enough.
- **Fitting:**
  - text that wouldn't fit its box or column is cut with "...";
  - the window keeps its size whichever tab is shown: it opens as tall as the Resources tab, and after that it's the user's;
  - the Tasks, Threads and Memory lists fill the window, so there's no spare space, and they scroll only when they're longer than it;
  - there's no horizontal scroll bar.
- **Resources tab:**
  - a 60-second CPU history graph with one line per core (core 0 included), and a legend;
  - a card per core: its load, the thread on it and its task, which tasks used that core in the last second, and a one-bar-a-second sparkline;
  - an MWC card: threads, SWIs sent to core 0, and futex sleeps and wakes.
- **Threads tab:** a tree like `top`'s forest view. Under each task come its core-0 parents (the tags the client gave), then their aux threads, each with the threads it made nested below. The columns are handle, core, state, CPU, time, moves, and a bar showing how its time split across the cores.
- **No flicker:** each frame is drawn into a sprite off the screen, then copied to the window in one go.  Tested on the Pi 4 with `T2load` (`MWCTest2 load`: two writers for 8 s, then three): the bars went 100/100/0 and then 100/100/100, the task showed 200% and then 300%, and the totals matched.

## 0.24: no GPU close inside another thread's GPU wait
- **Why:** Strada's close hard-locked the Pi on 0.19 and 0.23 (not even Ctrl+Break), and was clean on 0.20. The difference is what's served inside a core-0 thread's GPU wait. 0.23 serves everything there but waits that could block; 0.20 (by accident) left nearly all GPU requests for later. At a program's exit, a worker thread (Strada's compositor) closes its buffers and sync objects; served inside the main thread's wait, a close can free what that wait is on.
- **0.24:** inside a marked UpCall 6, never: V3DRender_Ioctl GEM_CLOSE, SYNCOBJ_DESTROY, R&01 (the sync-file close), nor any RISC3D/V3DRender SWI but the ioctl (Open, Close, Reset...). They're left for the callback, when core 0 is back in user mode. Waits are as in 0.23.
- `*MWCInfo`: "GPU closes N" among "left for later", and a line with the last 8 SWIs served inside GPU waits (SWI/r1), to see what was served if something goes wrong.
- **Not proved to be the cause** (a hard lock leaves nothing to read); it's the class of request that 0.20 kept out and 0.19/0.23 let in. **MWCTest18:** GEM_CLOSE, SYNCOBJ_DESTROY and R&01 from a worker aren't served inside a marked UpCall. MWCTest14 and 16 pass.

## 0.23: GPU checks from anywhere in the task's memory are served inside a GPU wait
- **Why:** on 0.20 and 0.21, 0 A.D.'s GL thread's GPU checks (riscos-mesa always sends them with timeout 0) were still left for later, about 6 a frame, and 0.21's probe never ran. `isblk` only read a request's structure if it lay inside the WimpSlot; the GL thread's lives on its stack, which UnixLib puts in a dynamic area. So every request "could block".
- **0.23:** the structure is read wherever the task can read and write it now, checked by the MMU itself (ATS1CUW on its first and last byte: no SWI, no abort). Timeout 0 is served inside; a timeout is probed (0.21); unreadable ones are left for later and counted.
- **RISC OS ('R') requests:** only R&00 (the sync-file wait, unless its timeout_ms is 0) and R&05 (RESERVE) are left for later; the rest (the sync-file close the GL thread makes per job, PRESENT, ...) never wait, and are served inside.
- `*MWCInfo`: "GPU waits left for later N (sync-file waits A, not readable B; probed: done C, not done D)".
- **MWCTest16** now has a fourth case, the request's structure in a dynamic area: 1,751 probed and served inside. All four cases pass; MWCTest11, 13 and 14 pass.

## 0.22: the Wimp task of a task whose threads came first
- !Cores showed a worker running "(not a Wimp task)" for 0 A.D.: its first threads were made before it called Wimp_Initialise, when Wimp_ReadSysInfo 5 gives 0, and MWC kept that. 0.22 fills the task's Wimp handle in when it serves the task, if it's still 0. That also lets Service_WimpCloseDown end such a task's threads. MWCTest17 (a thread made before Wimp_Initialise): *MWCInfo names the Wimp task.

## 0.21 (worker build 21): a GPU wait inside a GPU wait is tried with timeout 0 first
- **Why:** 0.20 left *every* forwarded GPU wait with a timeout for the callback, including 0 A.D.'s GL thread's command-list waits, which are nearly always already done. The GL thread then stalled until core 0 was back in user mode, and 0 A.D. lost 2–4 frames a second (as on 0.18).
- **0.21 (0 A.D.'s suggestion):** inside V3DRender's marked UpCall 6, such a wait (WAIT_BO or SYNCOBJ_WAIT) is first run with its timeout set to 0. If it's done (anything but -ETIME), that's its answer, served there, with the thread's own timeout put back in its structure. If not (-ETIME), the thread's registers are put back as they were and it goes back on the queue for the callback (once per serve). RISC OS ('R') requests are still left for later without trying. `*MWCInfo`: "(probed: done N, not done M)".
- **Also fixed:** T_RTRY (0.15) and T_FWDT (0.16) had been put on top of T_NAME's last 12 bytes; they and the new T_PRBG now follow it (T_SIZE 528). So worker build 21.
- **A Pi freeze on the way (12:38):** the first 0.21 build (without these two fixes, and without asking for a callback after putting a thread back) froze the Pi in MWCTest16; run again later it stopped BASIC with an instruction-fetch abort. The build here passes MWCTest16 in all three phases (signalled: 1,378 probes done, served inside; not signalled with a 3 cs deadline; not signalled with a deadline of now: 18 probes not done, put back, then served by the callback with -ETIME), and MWCTest11, 13 and 14.
- No interface change (level 10).

## 0.20: not a GPU wait inside another GPU wait
- **Why:** Strada 0.0.0.131 on 0.19 (its compositor on a worker): GPU fence waits of 150–230 ms (0.5 ms on 0.18), and a hang of the whole machine at close. 0.19 served *every* forwarded SWI inside a core-0 thread's GPU wait, including another thread's blocking GPU wait. That inner wait can be for work the outer thread has still to do, so it waits until its timeout (or for ever, at close) while the outer thread can't move.
- **0.20:** inside the marked UpCall 6, a forwarded V3DRender_Ioctl SYNCOBJ_WAIT or WAIT_BO with a timeout other than 0, or any RISC OS ('R') request, is left on the queue for the callback, which runs when core 0 is back in user mode. Busy checks (timeout 0) and everything else are still served inside. The check reads the request's structure in the task's slot, without a SWI. `*MWCInfo`: "GPU waits left for later N".
- **MWCTest15:** inside a marked UpCall, SYNCOBJ_WAIT and WAIT_BO with timeouts weren't served (at most the one in progress); with timeout 0, 963 were. MWCTest13 and 14 pass. Output in `results/mwc-0.20/`.
- No interface change (level 10).

## 0.19: forwarded SWIs served inside V3DRender's GPU waits
- **Why:** while a core-0 thread waits in V3DRender's `plat_wait` (SVC, WFI), MWC couldn't serve the task's forwarded SWIs: they waited for the whole GPU wait (0 A.D. with `V3DM$GLSpin 0`: about 3 a frame at 1–10 ms, the GL thread's busy checks).
- **0.19 claims UpCallV.** On V3DRender 0.56's marked `OS_UpCall 6` (r2 = &52443356 "V3DR", made before each GPU wait a program asks for, with `sleep` on or off), a point V3DRender declares safe to re-enter, MWC serves the paged-in task's forwarded SWIs, sleeping (WFI) between doorbells, until the poll word is set or 2 cs pass. Then it passes the UpCall on, unclaimed, so V3DRender's wait carries on as before. Other UpCall 6s (unmarked: FileSwitch's and the rest) are passed straight on. Not when nested inside a serve.
- `*MWCInfo`: "V3DRender GPU waits N, SWIs served inside them M".
- **UpCallV order:** handlers claimed later are called first. UnixLib (claimed when its ticker starts) sees the UpCall before MWC; if it claims (rc21: only for its own core-0 threads, `sleep on`), V3DRender ends the SWI at once and MWC's callback serves as usual. A TaskWindow (claimed at its load, before MWC) sees it after MWC.
- **MWCTest14** (not in a TaskWindow, which would claim it): a marked UpCall 6 from core 0 while a worker thread forwards SWIs: 301 served inside it before the thread set the word (1 cs); with the word never set, 971 served and back after 2 cs; unmarked, none. riscos-mesa's `gpu-glestest` with the GL thread on a worker (V3DRender 0.56) ran at 57.5 fps with 1,191 marked waits seen. Output in `results/mwc-0.19/`.
- No interface change (level 10); worker build 20.

## 0.18: level 10, the "serving" word
- **For UnixLib** (rc20 asked for it, for its UpCall 6 handler): `MWC_Info` now returns r9 = the address of a word that holds the handle of the aux thread whose forwarded SWI core 0 is running right now (set before the SWI is called and cleared after), else 0. It's in MWC's workspace, read without a SWI. It is exact, unlike scanning the aux threads for states 6 and 7.
- **MWCTest13:** a thread takes the word's CRC with a forwarded `OS_CRC`; it matches the CRC of the thread's handle, and core 0 reads 0 before and after. MWCTest12 passes too. Output in `results/mwc-0.18/`.

## 0.17: MWC_Core0Wait doesn't sleep past a pending forwarded SWI
- **The stall 0 A.D. found** (riscos-mesa 28test7; about 2 forwarded SWIs a frame waiting 1–10 ms, the GL thread's busy checks):
  - A forwarded SWI's doorbell can come while core 0 is in a SWI or a handler. Its callback then waits for core 0's next return to user mode through the kernel.
  - UnixLib's thread switcher returns to user mode by itself (from its callback handler), so the callback stays pending. If the next thing core 0 does is sleep in `MWC_Core0Wait` (UnixLib's idle thread, when the program's threads all wait, e.g. at riscos-mesa's swap), the WFI waits for the *next* interrupt, up to a centisecond. Only then does the SWI return and the callback run.
- **0.17:** `MWC_Core0Wait` returns at once (r0 = 3, as for an interrupt) when a forwarded SWI's callback is pending, so it runs as the SWI returns. `*MWCInfo`: "core-0 waits not slept for a callback N".
- **0.16b (in 0.17 too):** `*MWCInfo` also samples where core 0 is (pc, mode, module) whenever a forwarded SWI has waited over 1 ms, at each 2 cs tick, and shows the last 4.
- **MWCTest12** (a doorbell while core 0 spins in SVC, then `MWC_Core0Wait`): on 0.16 each wait slept 2.1 ms on average (longest 5.5 ms); on 0.17 it returns at once (0 µs). MWCTest6, 8 and 11 pass. Output in `results/mwc-0.17/`.
- No interface change (level 9); worker build 20 unchanged.

## 0.16 (worker build 20): how long forwarded SWIs wait for core 0
- **Why:** 0 A.D. (riscos-mesa 28test7, GL thread on a worker) measured a GPU busy check taking about 600 µs while core 0 ran the game's own code, and 6–30 µs while core 0 slept.
- **`*MWCInfo` now shows,** since MWC was loaded:
  - "waits for core 0": how many forwarded SWIs (and fault refreshes), their average and longest wait from being sent to being served (with the SWI), and how many waited under 10 µs, 100 µs, 1 ms, 10 ms and longer;
  - how long core 0 took to run them (average, longest, which SWI);
  - how many doorbells found core 0 in user mode with IRQs on (the callback runs as that IRQ returns) and how many elsewhere (in a SWI, a handler, or with IRQs off: served when core 0 next gets back to user mode).
- **No interface change** (level 9).
- **Pi 4, MWCTest8** (a thread making SWIs nonstop while core 0 runs BASIC): 30,208 waits, average 14 µs, 30,153 under 10 µs; the 25 over 10 ms are the level-8 pauses (longest 16 ms). Core 0 in user mode at 18,047 doorbells, elsewhere at 12,161. MWCTest11 passes. Output in `results/mwc-0.16/`.

## 0.15 (worker build 19): level 9, slot growth seen by worker threads; MWC_CurrentCore
- **The fault:** riscos-mesa's GL thread on a worker (28test3, 8000K slot) stopped with a data abort in `sysmalloc` (FSR &807) after UnixLib grew the slot with a forwarded `Wimp_SlotSize`. MWC re-captured the task's tables only at the end of the serving callback, after the thread was back on the queue, so it could touch the new memory first. MWCTest11 reproduces it on 0.14 (A), and also a slot grown on core 0 while a thread runs (B).
- **0.15:**
  - re-captures straight after serving `Wimp_SlotSize`, `OS_ChangeEnvironment` or `OS_ChangeDynamicArea`, before the thread runs again;
  - sends a worker's first translation fault in application space to core 0 for a re-capture, then retries the instruction; a second fault at the same address is real.
- **New SWI 25, `MWC_CurrentCore`:** r0 the core (0 = core 0), r1 the thread handle; answered on the worker.
- **Pi 4:** MWCTest11 passes (A, B, C, D), and MWCTest6 and 8 still pass. riscos-mesa's `gpu-glestest` with `V3DM$GLThread 1` and an 8000K slot, which faulted on 0.14, ran its 10 s at 59.7 fps; `*MWCInfo`: "after a slot SWI 12". Output in `results/mwc-0.15/`.
- **Worker build 19:** an RMLoad over 0.14 moves the cores to the new worker image (the build number changed).

## 0.14 (worker build 18): the sampler also shows SVC-mode pcs
- **Samples in any mode.** 0.13 kept a sample only when the interrupted code was in user mode. So a task stuck inside a SWI, a handler or a filter (Strada's 16:56 stop: 44 s with no samples) showed nothing.
  - 0.14 keeps every sample, with its mode.
  - `*MWCInfo` prints `user pc &… , lr &…`, or `SVC  pc &…` (no lr: the ticker can't see the interrupted SVC lr), or `mode &…  pc &…`.
  - An SVC pc in ROM (&FC……) is the kernel or a ROM module. One in RMA is a module or a handler a program left behind.
- **Samples are 16 bytes now** (pc, lr, time, SPSR), at MW_SMP 1600. MW_SIZE is 1728.
- **Tested:**
  - `test/mwctest10.bas` (T10go: a Wimp task waiting 3 s in `INKEY`, so in OS_Byte 129) gave `SVC pc &FC0467A8` samples;
  - MWCTest9 gave user samples in BASIC as before, with SVC ones between;
  - MWCTest4–8 pass (core 0 at 81% under a SWI stream). Output in `results/mwc-0.14/`.
- **The module** is `dist/MWC,ffa`, with 0.13 kept as `dist/MWC13,ffa`; on the Pi as `Test.MWC.MWC14`, loaded.

## 0.13 (worker build 18): *MWCInfo says where core 0 is stuck
- **A pc sampler.** Every 2 cs a ticker checks whether one Wimp task has had core 0 for over a second (since its Wimp_Poll returned). If the interrupt it runs under came from user mode, it keeps the interrupted pc and the user lr.
  - **Where it reads them:** the kernel's outermost interrupt frame, at the IRQ stack's top: SPSR at −12, pc at −4. This was found with a probe (`*MWCSnap`, not kept) on this ROM. The frame is only used when its SPSR says user mode, so another layout gives no samples rather than wrong ones.
  - **What `*MWCInfo` shows:** the last 8, newest first, kept after the task has gone, with the total count. With none, it shows the sampler's state.
  - **How to read them:** look the pcs up in the program's symbols to see where it's stuck. Strada's 09:50 stop needed a manual memory read to get these.
- **A closed-down note.** The "core 0:" line keeps the task core 0 was last given to (MW_HOLD), even after Wimp_CloseDown. It adds "(it has called Wimp_CloseDown: it's ending)" when that task has closed down but not yet exited.
- **Interface:** no change (level 8). The worker code is unchanged.
- **Tested:**
  - `test/mwctest9.bas` (T9go, started single-tasking on purpose: it stops the desktop for about 6 s). Its samples were all in BBC BASIC's ROM code, and the note appeared after its Wimp_CloseDown. See `results/mwc-0.13/`.
  - MWCTest4–8 pass on 0.13 (core 0 83% under a SWI stream).
- **The module** is `dist/MWC,ffa`, with 0.12 kept as `dist/MWC12,ffa`; on the Pi as `Test.MWC.MWC13`, loaded.

## 0.12 (worker build 18): level 8, serving of forwarded SWIs bounded
- **The problem (0.11 and before):** a thread making SWIs nonstop starved core 0. Each forwarded SWI rang the doorbell, and the interrupt plus callback served it at once. At about 350,000 SWIs a second, core 0's own code got 1% (MWCTest8). In Strada's stage 2 that kept the pump's `usleep` and Wimp_Poll from ever running (the 07:45 stop on 2 Dec).
- **The fix:** core 0 spends at most 40% of each 10 ms window serving forwarded SWIs (SERVE_PCT). The time counted is each callback's own, plus 2.5 µs for its interrupt and callback (SERVE_OVH).
  - When the budget is used up and SWIs are still waiting, serving pauses until the next centisecond tick (`OS_CallAfter 1`), which starts a new window.
  - While paused, neither doorbells nor the Wimp post-filter ask for a callback.
- **Visible to clients:** `MWC_Info` r8 = 8. `*MWCInfo` adds "serving paused at the limit N".
- **Tested** by `test/mwctest8.bas` (T8go): a BASIC loop on core 0 kept **83%** of its speed against a nonstop SWI stream (1% on the first try, which bounded each callback alone). The stream was still served, at about 61,000 SWIs a second, and serving paused 26 times. MWCTest4–7 pass on 0.12. Output in `results/mwc-0.12/`.
- **The cost:** a SWI-heavy aux thread now gets at most about 40% of core 0, even when core 0 has nothing else to do. Batch the I/O: one SWI that reads 64 KB costs as much of the budget as one that reads 1 byte.
- **The module** is `dist/MWC,ffa`, with 0.11 kept as `dist/MWC11,ffa`; on the Pi as `Test.MWC.MWC12`, loaded.

## 0.11 (worker build 18): no RMKill/RMLoad under a running task
- **The bug (0.10 and before):** RMKill, or an RMLoad over MWC, is a *fatal* finalisation, and MWC only refused non-fatal ones (RMTidy). So it freed the threads and task records of tasks still running. Their exit handler was still MWC's, in the old module's freed code, with r12 a freed record. Such a task's exit then jumped into freed RMA. This is the likely cause of the hard freeze at 21:20 on 1 Dec, as Strada's window closed after MWC had been reloaded under it.
- **The fix:** finalisation is refused with "MWC is in use: a task that has used it is still running (quit it first)" while any task with an MWC record is still running: a Wimp task TaskManager still knows, or the program paged in. Records of tasks that have gone don't block it.
- **The worker image is byte-identical to 0.10's,** so the build stays 18 and the cores aren't restarted.
- **Tested** by `test/mwctest7.bas` (T7go): a task makes a thread, then TestAgent RMLoads MWC under it.
  - On 0.10: the RMLoad went through and the task's exit handler (&206C2724) pointed into the old, freed module. The test put the original back by hand.
  - On 0.11: both RMLoad and RMKill are refused, the handler and the thread are intact, and an RMLoad once the task has gone works.
  - MWCTest4, 5 and 6 pass on 0.11. Output in `results/mwc-0.11/`.
- **The module** is `dist/MWC,ffa`, with 0.10 kept as `dist/MWC10,ffa`; on the Pi as `Test.MWC.MWC11`, loaded.

## 0.10 (worker build 18): level 7, *MWCInfo for post-mortems
- **The last 3 thread faults are kept** after their threads and tasks have gone (in the scheduler block). `*MWCInfo` shows them, newest first: the handle, the Wimp task, the kind, pc, address, FSR, the thread's lr and sp, and how long ago. Before, a faulted thread's details went with its task (Strada's stage-2 freeze, 2 Dec).
- **`*MWCInfo` says who has core 0:** "in the Wimp", or "Wimp task &… since its Wimp_Poll returned, N ms ago", and the task paged in. A desktop that has stopped while `*MWCInfo` still answers then names the task that isn't calling Wimp_Poll.
- No interface change (still level 7).
- **Tested** by `test/mwctest6.bas` (T6go): pass, with an undefined instruction and a data abort, read back after `MWC_ThreadFree`. `MWCTest4` and `MWCTest5` pass on 0.10. Output in `results/mwc-0.10/`.
- **The module** is `dist/MWC,ffa`, with 0.09 kept as `dist/MWC09,ffa`; on the Pi as `Test.MWC.MWC10`.

## 0.09 (worker build 17): level 7
- `MWC_SetForwardWord`, for Strada's stage 2 (see `INTERFACE.md`).
- **Tested** by `test/mwctest5.bas` (T5go): pass. `MWCTest4` passes again on 0.09.
- **The module** is `dist/MWC,ffa`; on the Pi as `Test.MWC.MWC`, with 0.08 kept as `MWC08`.

## 0.08 (worker build 16): level 6
- `MWC_ThreadSuspend`/`MWC_ThreadResume` (see `INTERFACE.md`).
- Core0Wait's sleep counts as idle in `MWC_ReadCore0`.
- 0.07 had added the fast PagesSafe path (no private tables, nothing to patch).
- **Tested** by `test/mwctest4.bas` (T4go): all pass. Output in `results/mwctest4-0.08.txt`.
- **ffmpeg AV1:** rc8 against rc11, core 0 85% against 7%, in `results/ffmpeg-rc11-0.08/`.
- **The module** is `dist/MWC,ffa`; on the Pi as `Test.MWC.MWC`, with 0.06 kept as `MWC06`.

## 0.06 (worker build 15): level 5
- `MWC_CacheOp` and `MWC_Core0Wait` (see `INTERFACE.md`).
- Tested by `test/mwctest3.bas` (MWCTest3, run by the T3go Obey file in a TaskWindow): all pass on the Pi 4. Output in `results/mwctest3-0.06.txt`.
- The module is in `dist/MWC,ffa` (md5 77e05302…). Loading it over 0.05 moves the idle cores to the new worker block.

## Results
`results/`: Pi 4, stock 5.31 ROM, through TestAgent, 30 Nov 2026. See
`PIMWC-DESIGN.md` (MWC 0.01).
