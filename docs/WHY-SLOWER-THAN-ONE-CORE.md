# Why programs can run slower with MWC than on one core, and the design changes (9 Dec 2026, updated 22 Dec)

**26 Dec (MWC 1.21 to 1.24):** computing is as fast as it was. 1.22 stops a big slot that grows from holding up the desktop. 1.24 suspends a thread in about 2 µs instead of up to 1 ms, which is what a garbage collector waits for. [`BENCHMARKS.md`](BENCHMARKS.md) has every version's figures, and says what got slower.

**Since then (22 to 24 Dec, MWC 1.17 to 1.20):** 1.20 changes none of this for ordinary programs: it gives graphics drivers a quick way to clean every core's cache. 1.19 stops long SWIs from taking all of core 0's time, and serves faster when every task is idle. 1.17 added thread priorities. 1.18 starts a higher-priority thread at once when every worker is busy (Pi 4: 775 µs on average before, 1.6 µs now; ARMX6: 422 µs, 3.7 µs now), and a pending timed wait no longer slows every worker's tick.

**20 Dec (MWC 1.12–1.16):** 1.12 made finding the tasks a page move concerns faster (60 µs a move on a Pi 4, from 94; 245 µs on the ARMX6, from 463). On the ARMX6, 1.15's L2 prefetch nearly trebled main-memory reads (139 to 393 MB/s), which took about 13% off 0 A.D.'s render time per frame. Nothing in this review was reopened.

**Where it stood on 19 Dec (MWC 1.09):** all four items are done. Item 1, page moves holding every worker, was the last. MWC 1.08 found and fixed the page-move corruption behind it: the kernel copied a page core 0 didn't map without cleaning the workers' caches first. MWC 1.09 then holds only the tasks a move concerns, for 20 µs on a Pi 4 (893 µs before) and 99 µs on the ARMX6 (390 µs). In a Strada stage-2 run, page-move holds fell from 805 ms to 0. The section **"1.07 to 1.09 (17–19 Dec)"** at the end has the details.

**Where it stood on 12 Dec:** the main causes found on 9 Dec have been fixed in MWC 0.44–0.46c and UnixLib rc47–rc68. Strada, the program that showed the problem, is now **faster** with its main thread on a worker than without MWC: Octane 5,123, against 4,431–4,508 without MWC and 4,947 for a normal start. The section **"What happened next (10–12 Dec)"** at the end has the measurements and what is left. The rest of this document is the original review, kept as it was.

**Status on 9 Dec: a code review.** The Pi wasn't booting, so nothing here was measured on native; the ROL figures were measured under QEMU. Three separate reviews fed into it (native mwc.s, ROL MWC, UnixLib rc46's MWC runtime), plus ROL timings from a new benchmark, `mwcb` (`Multicore/mwc/rol/test/mwcb.c`).

**The principle: a worker should wait for core 0 only when it needs something that needs the task's Wimp context.** Today it waits in four other places as well. Native is the source of truth, so each change is designed for native first, and ROL then follows.

## What the evidence says
- **Pure computation runs at full speed on a worker:** NavierStokes, and mwcb's compute loop (0.83–1.16× under TCG noise). So the loss comes from *events*: calls to core 0, page moves, locks and mapping changes.
- **Strada stage 2 on ROL:** 137–167 against 378–447 without MWC. About 5,000 calls to core 0 per Octane run before ecb46e9.
- **Native Strada:** Crypto runs 2–4× slower in stretches, with the same compiled code. There are about 35 page moves a second, and each one holds every worker.
- **mwcb on ROL** (QEMU `-smp 3`, ns per operation, main thread against worker):

| | Main thread (MWC loaded) | Worker | Without MWC |
|---|---|---|---|
| A SWI sent to core 0 (OS_ReadMonotonicTime) | 2,000 | **673,000** → 202,000 after the two ROL fixes below | 2,400 |
| pthread_mutex lock + unlock | 88–126 | **324–460** | 95 |
| malloc + free 256 KB (PMP) | 53,000–122,000 | 31,000–58,000 | 54,000 |
| Touch a fresh 256 KB block | 30,000–99,000 | 38,000–63,000 | 33,000 |
| OS_SynchroniseCodeAreas, 4 KB | 440,000 (NativeSupport) | **6,000** (in the helper) | 417,000 |

- **ROL's `*MWCInfo` breakdown:**
  - Before the fixes: a round trip to core 0 took **658 µs**. 439 µs of that was to being served; finding the paged-in task took 220 µs per callback (a read of `/proc/self/maps`). A mapping resync took **4.3 ms**.
  - After the fixes: **190 µs** (102 µs to being served), and 11 µs to find the task.

## Where workers wait on core 0 when they needn't

### 1. Page moves hold every worker (native)
- **Where:** `s_unsafe` → `SC_HOLD` + `wait_idle` (mwc.s about lines 4395–4432). `wait_idle` doesn't interrupt the workers, so a running worker sees the hold only at its next 1 ms tick, while core 0 spins.
- **`pages_safe` (2305) then scans every L2 entry of every threaded task for each move:**
  - 256 entries per MB of slot, times the pages moved;
  - plus an `OS_Module` claim and free;
  - then `bump_gen`, which makes every core do TLBIALL + ICIALLU + BPIALL (`setttb`) even when nothing was patched.
- **Cost:** for a 200–400 MB task, roughly 0.3–1 ms of hold per move. Moves come in bursts, and the 1 ms tick paces the cycle, which fits Strada's exactly repeating slow timings.
- **Change (native 0.44):**
  - **Hold only when a moved page is visible to threads:** a logical address in a threaded task's slot, or in an area those tasks use. A page with logical address −1 (`MW_HNONE`) needs no hold at all.
  - **Patch by logical address:** the L2 index is the address >> 12, given in Service_PagesUnsafe's block. The cost then grows with the pages moved, not the table size.
  - **Bump the generation only when an entry was patched;** drop ICIALLU/BPIALL from `setttb` (the A72's I-cache is physically tagged).
  - **When a hold is really needed,** send an SGI to the workers so they stop in µs, not at the next tick.
- **ROL follows:** the equivalent is the map generation word + `sync_all` (2.5–4.3 ms each, a full read of both `/proc` maps).
  - Ask ROL-Testbed to record the changed range(s) in the generation page, and resync only those.
  - After a forwarded OS_DynamicArea 22, map exactly its pages.

### 2. Calls to core 0 wait for the task's Wimp turn even when they don't need it (native and ROL)
- **Where:** `serve_body` (about 2876) serves only threads of the task paged in now (`cur_id`). On top of that comes a serving budget (40% of each 10 ms; `defer` waits for the next centisecond).
- **Why it's too strict:** every SWI must run on core 0 (RISC OS isn't multicore-safe), but only some need the task's turn:
  - those whose registers point into application space (&8000 up to the top of the slot);
  - those that depend on the current task: Wimp_*, Toolbox_*, OS_GetEnv, OS_ChangeEnvironment, OS_Exit, OS_ReadDefaultHandler, and handler- and callback-setting SWIs whose addresses are in application space.
- **What workers actually call:** UnixLib keeps its heap, mmap blocks and thread stacks in dynamic areas, so most calls point outside application space. That covers OS_DynamicArea 21/22 (the commonest by far), OS_File/OS_GBPB/OS_Args with heap buffers, and OS_ReadVarVal.
- **Change (native 0.44, interface level 13):**
  - Serve a forwarded SWI in **any** task's turn when no register r0–r9 lies inside the calling task's application space and the SWI isn't on a short "needs the task" list. Otherwise wait for the task's turn, as now.
  - A number that merely looks like an address only means a wait, never a wrong answer.
  - These calls skip the budget. Record "served at once" against "waited for the turn" in the SWI table.
- **ROL follows** with the same rule in `serve_callback`.

### 3. UnixLib holds its global lock across calls to core 0 (native and ROL)
- **Where:** once MWC is on, every pthread mutex, condvar and rwlock operation, and every malloc miss, goes through one program-wide lock (`bkl`). That is the 56 → 213 ns on native, and 88 → 460 ns on ROL.
- **Some callers hold that lock while a SWI is sent to core 0:**
  - mmap, munmap and mprotect (`pmp_list` → OS_DynamicArea 21/22);
  - `write`, `read` and stdio;
  - heap growth;
  - `tzset`.

  Every other thread then waits a whole round trip.
- **Change (UnixLib):**
  - give pthread mutexes a futex fast path (0/1/2), with the bkl only for bookkeeping;
  - drop the bkl around SWIs (reserve under the lock, call, then publish);
  - skip zeroing for malloc's own big blocks, and zero outside the lock;
  - `realloc`/`calloc`/aligned allocation through the per-thread cache;
  - bookkeeping-only `PROT_NONE` (no OS_DynamicArea 22) for JSC's commit/decommit;
  - cache `tzset`.
- **Measure first:** `UnixLib$LockStats` and `__pmp_stats`.

### 4. Smaller items
- **Native tick:** the 1 ms tick saves all 32 D registers every time, and requeues even when nothing else is waiting.
- **ROL:**
  - `need()` scans RISC OS's whole fd directory with a stat per fd: cache inode → fd.
  - `self()` scans 255 threads per helper SWI: index it.
  - The scratch buffer in `sync_all` is mmap'd/munmap'd every time, causing TLB shootdowns under QEMU.

## Done on ROL already (build after ecb46e9)
- **`cur_task` uses the Wimp handle when exactly one helper has it,** and reads /proc only otherwise: 220 → 11 µs.
- **`MWC_Core0Wait` waits on the caller's word and MWC's "a call waits" word together** (`futex_waitv`), and the helper wakes that word. Core 0 sleeping in UnixLib's waits is woken at once, not through SIGUSR2 → IRQ → callback.
  - **Native equivalent:** already there, because WFI wakes on the doorbell interrupt.
- **Result:** a worker's call to core 0 went from 658 to 190 µs.

## Order of work
1. **Native 0.44:** narrower holds (item 1) and serving SWIs in any turn when no Wimp context is needed (item 2).
2. **UnixLib:** the mutex fast path and no bkl across SWIs (item 3).
3. **ROL:** follow items 1–2, plus ranged resyncs from ROL-Testbed.
4. **When the Pi is back:**
   - install 0.43 for the hold counters;
   - then 0.44;
   - then a PMU restart to compare cycles, TLB and I-cache refills in a slow window against a fast one.

## Done in MWC 0.44 (9 Dec 2026, repo 4da64d5): native and ROL, interface level 13

**Native (`mwc.s`, `dist/MWC44,ffa`, md5 bb0758cd…).** Built, not tested: the Pi isn't booting.
- **Serve in any task's turn.** `isfree`, called from `serve_body`, serves another task's thread at once when two things hold:
  - its SWI needs no Wimp context: one of RISC OS's own SWIs that doesn't depend on the task;
  - none of the registers that SWI takes is inside application space.

  The list is in INTERFACE.md, level 13. `*MWCInfo` counts these.
- **`pages_safe` fast path.** When every moved page is outside application space and outside MWC's own private-table blocks, no private entry can hold them, so MWC skips:
  - the per-entry scan;
  - `bump_gen`, the workers' TLBIALL+ICIALLU+BPIALL reload.

  Instead core 0 issues TLBIALLIS + ICIALLUIS + BPIALLIS. `*MWCInfo` counts these moves.
- **Not done yet:**
  - **skipping the hold** for pages no thread can see. A DA page may be written by a worker, so it still needs the hold; an unmapped page can be in a parked slot, so it needs the scan before the hold can be skipped;
  - **an SGI to stop workers at once.** MWC has no worker IPI yet;
  - **budget exemption** for calls served in any turn.

  All three are worth doing once the counters are read on the Pi.

**ROL (`rol/MWC,ffa`, md5 013bb191…).** Tested under QEMU `-smp 3`.
- **The same rule** in `needs_no_task`.
- **Finding the paged-in task** by Wimp handle: 220 → 11 µs.
- **`Core0Wait` uses `futex_waitv`.**
- **A forwarded DA call waits for the watcher's sync** rather than syncing itself.
- **Sync costs:** `sync_all` keeps its scratch memory and runs one at a time, at about 1.3 ms (was 2.5–4.3 ms). RISC OS fds are cached by inode, and `self()` uses a tid index.

**ROL results:**
- **Round trip to core 0:** 658 → 190 µs.
- **Regression tests:** MWCL2/3/4/5 and `exitt q` pass.
- **`exitt b` (a polling Wimp task):** its worker made 6,523 rounds of map + unmap + a forwarded call in 10 s; 74 calls were served in another task's turn.

**UnixLib's part (the big lock) is theirs:** since done in UnixLib rc47 to rc68 (below).

## What happened next (10–12 Dec): measured on the Pi 4

### MWC
- **0.44 on the Pi,** then **0.44a.** 0.44a took the file SWIs back off the any-turn list: a handle number alone can't say whether the file is on a local disc. It also narrowed the dynamic-area SWIs to areas 256 and up, and OS_DynamicArea 21/22. A task's exit now kills only its own threads.
- **0.45 (level 14):** faults go to the faulting thread's handler. **0.45f:** core 0 recovers the scheduler lock from a holder stuck for 125 ms; TLBs are invalidated on every core after served page-table SWIs.
- **0.46:** file SWIs (OS_GBPB 1–4, OS_BGet/BPut, OS_Args 0–3/5/6) are served in any task's turn again, but only on handles that FileSwitch says, at each serve, are on a local disc.
- **0.46a/b:** `*MWCInfo` gives each forwarded SWI's longest wait and the pc and lr that called it. That's how the next two finds were made.
- **0.46c:** OS_PlatformFeatures 34 is served in any task's turn. The 415 ms OS_PlatformFeatures wait in Strada's start-up turned out to be JSC's own CPU probe (`riscosCPUHasLPAE`) running on the worker; Strada 0.0.0.197 now probes on core 0 first.

### Page-move holds (item 1): no longer a cost
- **A day's use on 0.47a:** 9,760 holds, 65 ms in all, longest 143 µs (about 7 µs each).
- **The pages_safe fast path covers almost every move:** pages outside application space need no table scan and no worker reload.
- **Still not done:** skipping the hold altogether and an SGI to stop the workers at once. The numbers above say neither is needed yet.

### UnixLib (item 3)
- **The lock work:**
  - rc47: a mutex fast path;
  - rc63/rc65: per-thread malloc and free caches;
  - rc66: takings halved;
  - rc67/rc68: mmap "map ahead", claiming up to 512 KB at once;
  - an opt-in cache depth (`UnixLib$MallocCacheDepth`). Strada uses 2.
- **Strada stage 2, aux lock takings:** about 264,000 at depth 1 → 157,000 at depth 2.
- **OS_DynamicArea calls forwarded to core 0 per Octane run:** 3,000–3,500 → 2,318 with map-ahead.

### Strada stage 2 (Octane, Pi 4)

| Build | Score |
|---|---|
| Without MWC | 4,431–4,508 |
| A normal start (main thread on core 0, helpers on workers) | 4,947 |
| Stage 2, MWC 0.45f | 4,648 |
| Stage 2, MWC 0.46a, UnixLib rc66 | 4,955 |
| Stage 2, 0.0.0.196 (bigger JS heap) | 5,019 |
| **Stage 2, MWC 0.46c, rc67, cache depth 2** | **5,123** |

### What is still slow
- **Core-0 stalls at start-up:** single forwarded calls (an OS_DynamicArea from a shared library) wait 200–430 ms. Core 0 takes no callback for that long while a helper task starts and loads its libraries. Strada is chasing the hold. MWC 0.47 will split each wait into "until core 0 took the callback" and "until it was served", to show which half.
- **OS_GBPB:** about 460 calls wait about 440 ms per run. Core 0 is in the SD card driver then (BCMSupport), so it is the card, not MWC.
- **OS_ChangeDynamicArea:** about 180 calls, about 300 ms. These are heap growth on core 0's turn.
- **Planned for MWC 0.47b:**
  - a TTAS scheduler lock with `wfe` on the workers;
  - fault delivery and resume without a requeue;
  - the timer divisions worked out once at load.

### ROL
Unchanged since 0.44, apart from following native's SWI lists (0.46, 0.46c) and the filing-system name fix (0.47).

## 1.07 to 1.09 (17–19 Dec): item 1 finished
- **1.07:** `OS_ReadMonotonicTime` is answered on the worker from the kernel's own word, and page-move holds can be narrowed to the tasks that map a moving page (`MWC$PageHold narrow`, off by default then).
- **1.08: the page-move bug.** When a page core 0 didn't have mapped (the kernel's 'Nowhere') moved, the kernel copied it through uncached mappings and skipped the cache clean, so a worker's last writes still in its cache were lost or later landed in the old page. MWC now cleans each such page out of every cache at Service_PagesUnsafe, cacheably mapped at a scratch page of its own (and from the PL310 L2 on the A9). It does this again at Safe, and for a whole slot when a task's threads end.
- **1.09: cheaper and narrower.**
  - Narrowed holds are the default (`MWC$PageHold all` gives the old ones).
  - The held cores are stopped at once by a doorbell, not at their next tick.
  - At Safe, only the table entries found at Unsafe are patched.
  - Pages no private table maps aren't cleaned.
- **Measured:**

| | 1.07 | 1.09 |
|---|---|---|
| Threads held per move, Pi 4 | 893 µs | 20 µs |
| Threads held per move, ARMX6 | 390 µs | 99 µs |
| Unrelated JIT threads' loss per move (mix test) | — | about 5× less on the Pi, 2× on the ARMX6 |
| Strada stage 2 (Pi 4): time held for page moves in a run | 805 ms | 0 |

  Octane and frame rates didn't change, so page moves were no longer Strada's limit by then. MWCTest46 (page moves under load) passes 18/18 on the Pi and 17/17 on the ARMX6.
- **Still slow, not MWC:** start-up stalls while a helper task loads, and OS_GBPB time in the SD driver (above). The ARMX6 Octane EarleyBoyer hang is YarrJIT's unaligned loads, the same on 1.07.

---
Copyright (c) 2026 Andrew Youll. MIT licence (see [LICENSE](../LICENSE)).
