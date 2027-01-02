# Changelog

MWC versions and their interface levels (`MWC_Info` r8). The native builds (Raspberry Pi 4, and the i.MX6 from build 59) and the RISC OS on Linux build share version numbers from 0.44 on. Full details of each interface level are in [INTERFACE.md](INTERFACE.md).

## Titanium test build (Cortex-A15; not released, not run on a Titanium yet)
MWC on the Elesar Titanium (AM5728, two Cortex-A15 cores), with one worker core. `build.sh` makes it as `dist/test/MWC-Ti`, beside the Pi 4 and i.MX6 modules, which don't change by a byte. How to try it: [`titanium/TESTING.md`](titanium/TESTING.md). What is Martin Eastwood's, what is from MWC and what is new: [`titanium/CREDITS.md`](titanium/CREDITS.md).

**By Martin Eastwood** ([RiscOSOne/MWC](https://github.com/RiscOSOne/MWC), his port only, not the rest of his repository; MIT licence). He ported MWC 1.21 and tested it on a real Titanium:
- `titanium.inc`: checking for a Titanium, starting core 1 and switching it off, its interrupts and doorbell, and `*MWCReset`.
- The `PLAT_TI` parts of `mwc.s` and `src/`: the virtual timer, core 1's interrupt handling and start-up, and stopping it before a restart.
- The hardware test log, `titanium/tests/Titanium.txt`.

**By Andrew Youll,** on top of that:
- Martin's port brought up to MWC 1.27, then to 1.36 (test 7, below), so it has every fix since 1.21. The Titanium's errors are now &824440 to &82444D (64 to 77), as 1.27 uses 40.
- The other ways of stopping core 1 that Martin's released module didn't use are left out. Without them his 1.21 source still made the same module, byte for byte.
- **Cortex-A15 erratum 798181:** after a page of memory moves, core 1 could still be using the old one. Core 0 now does the extra step ARM asks for, then waits for core 1 to finish (5 ms at most). In `titanium.inc` (`a15_tlb`) and `src/` (`A15TLB`, `l1_answer`).
- **`*MWCInfo` shows the A15's settings:** its revision, whether the ROM has turned on the workarounds for errata 798870 and 801819, and how often core 1 was asked for 798181. MWC doesn't change those two settings.
- **From a review of the port:** a program's private page table is no longer freed while core 1 sleeps on it (core 1 is woken first); a restart works if core 1 has stopped at a fault; core 0's thread register is cleared at load, as on the i.MX6, or UnixLib could take core 0 for a worker.
- **Cortex-A15 erratum 799270:** core 1 starts and stops taking the other core's cache and TLB messages (ACTLR.SMP) with the extra read ARM asks for. Without it, switching core 1 off for a restart could lock up.
- **TI's erratum i878:** the processor can lock up if it writes to memory directly and through the chip's L3 bus (to the memory controllers or tiled memory) at the same time. MWC sets the two register bits TI gives, which make it far less likely.
- **Not cured by MWC:** TI's erratum i729 says memory can hang after a warm restart, unless the board turns it into a full reset or resets the memory itself. That may be why some ROMs froze. ARM's 799271 has no cure; ARM believes it is very rare on two cores.
- **Core 0 has a doorbell,** as on the Pi 4 and i.MX6. In the port as it came, a RISC OS call from the worker core waited for core 0's next clock tick, up to about 10 ms. The worker now sets off an interrupt line that nothing on the chip uses (159), which RISC OS passes to MWC like any device's. MWC tries it as it loads, and goes back to the tick if it doesn't work. `*MWCInfo` says which, and `*MWCDoorbell off` goes back to the tick for comparison. `tests/a15/doortest.py`.
- **Erratum 798870:** ROOL's current Titanium ROM source turns its workaround on, so MWC only reports it.
- **From a second review, by a session that hadn't seen the code:**
  - The word that tells the chip's ROM to start core 1 is cleared once it has started. It outlasts a restart, so one that MWC didn't hear of could have sent core 1 to memory that was something else's by then.
  - If core 1 starts but MWC can't load, core 1 is stopped again, or a new error (&82444C) says to switch off and on.
  - A restart no longer waits for ever for a core 1 that can't answer.
  - The clock MWC times by is measured at load. TI's manual says software must set its rate, and ROOL's ROM source doesn't. If it isn't what we assumed, the measured rate is used.
  - After a cancelled `*MWCReset`, a program can still end tidily. An idle worker's timeouts could be up to about 10 ms late, rarely; mended.
  - `*MWCInfo` shows the clock rate, whether the two cores' clocks agree, and how many doorbells core 1 has had.
- **Test 7 (2 Jan 2027): brought up to MWC 1.36 (a test build itself),** so it has every fix since 1.27: a thread's failed call keeps its own error, a program that crashes inside a call for its thread leaves nothing behind, page moves no longer stop the worker core for a big program, and 1.36's barriers between the cores. The Titanium parts of the source are in `src/` now, with the rest. The "starts with a worker idle" figures in `*MWCInfo` no longer count cores a Titanium hasn't got, and `*RMKill MWC` says why it can't (&82444D, 77). Checked in an emulator and by review, as test 6 was. A kit of steps to double-click: [`titanium/kit`](titanium/kit/ReadMe.txt).
- `tests/a15/a15test.py` checks the 798181 code on two emulated Cortex-A15s. The emulator doesn't have the fault itself, so only a Titanium can show the cure.

## Since MWCJobs 1.35.1 (source only: no change to the modules)
- **The native source is in 28 files now, not one of 17,500 lines:** `mwc.s` includes them from [`src/`](src/README.md). Nothing else has changed: both native modules are, byte for byte, the 1.35 beta's.

## MWCJobs 1.35.1 beta (31 Dec 2026; MWC itself is still 1.35)
- **MWCJobs has `mwcj_kernel_swi` and `mwcj_kernel_swi_c`** (asked for by Matthew Phillips). They're used like the C library's `_kernel_swi` and `_kernel_swi_c`, and work in a job on a worker core too: registers in and out apart, a `_kernel_oserror` back, and the C flag. `mwcj_swi` is unchanged, so are programs that use it, and so is the BASIC library. `h.mwcjobs` now includes `kernel.h`. The library and the ready-made C examples are built again, with Norcroft C 5.97. Test: `tests/kernelswi`, passed on the Pi 4, the ARMX6 and RISC OS on Linux (in QEMU).
- **[MWCCLib](https://github.com/adyoull/riscos-mwcclib)** is out: it lets DDE C programs use `float`, `double` and the maths functions on the worker cores. The guides say how to use it with MWCJobs.

## 1.35 beta (build 135, 30 Dec 2026)
The seventh beta: [`RELEASE-NOTES-1.35-beta.md`](RELEASE-NOTES-1.35-beta.md). The interface is unchanged (level 17). 1.28 to 1.34 were test builds.
- **Moving !Cores no longer stops MWC loading.** The modules and `LoadMWC` are now in `!Boot.Resources.!Cores`, and the desktop !Cores, without them, can be anywhere else. `PreDesk-MWC` runs `<Boot$Dir>.Resources.!Cores.LoadMWC`. If that isn't there, it uses an older MWC in `Utilities.!Cores`, and with neither the start-up just goes on.
  - The desktop !Cores keeps a small `LoadMWC` that loads the modules in `!Boot.Resources`, so a `PreDesk-MWC` from 1.27 or earlier still works while !Cores is in `Utilities`.
  - The zip has `Resources.!Cores` and `Utilities.!Cores`, named for where each one goes.
- **A thread's failed RISC OS call keeps its own error (from Strada; every build).** RISC OS and its modules use a few error blocks over and over. When a call from a worker core failed, the thread was given the address of one, and core 0 could put another error there before the thread read it. So a program could now and then see the wrong error: Strada had sockets that failed with "No such file or directory" where only "would block" makes sense. MWC now copies the error to the thread's own memory before anything else runs. A thread's last four errors stay good. A block the program passed in itself (`OS_GenerateError`, `MessageTrans_ErrorLookup`) is given back as before, and calls that succeed cost nothing more.
  - `tests/errors/ErrCopy` makes core 0 fail other calls while the workers read theirs. On 1.27, 1,693 of 6,000 errors were wrong on the Pi 4 and 1,935 on RISC OS on Linux (in QEMU); with a shorter wait, 986 on the ARMX6 (a test build). With the fix, 0 of 12,000 on each of RISC OS on Linux, the ARMX6 and the Pi 4.
- **A program that crashes inside a call for one of its threads no longer leaves anything behind (native builds).** If RISC OS crashed while core 0 was running a call for a worker, and the program then ended without MWC's exit handler, its thread was counted as alive for good: MWC couldn't be replaced, and the i.MX6's clock cap stayed on. Worse, the next program given the same memory, if it was the same size, could be taken for the old one. Its threads then ran with the old program's memory map and stopped at once ("undefined instruction"), or used the old one's fault entry. Now the thread is ended, the record goes, and a program that starts where MWC can't tell whose memory it has is checked. Programs outside the desktop only: MWC already saw desktop programs end. `*MWCInfo` counts the threads ended this way. Tests: `tests/deadserve`. On the Pi 4 and the ARMX6: two crashes each, and all 12 checks after them pass.
- **RISC OS on Linux: after such a crash, threads in every other program could stop getting answers.** If the program had been started from the desktop, core 0 stayed marked as busy with its call, so no thread's call to RISC OS was answered again until a restart, and a program could freeze the desktop as it quit. Now MWC notices that the program has gone, ends its threads and carries on. By reading, 1.27 has the fault too. Tests: `tests/deadserve` (`die2` and `serve`), run in QEMU, not on real hardware.
- **Page moves no longer slow a machine down when a big program has threads (from Strada; native builds).** RISC OS tells MWC of each page of memory it moves or gives to a driver by number, so that no thread writes to it meanwhile. With 1.30 (a test build) and four tabs open in Strada on the Pi 4, one request for 64 MB of graphics memory held the desktop for 22 seconds. There were three causes, all also in 1.27:
  - A program that crashed, or ended without MWC's exit handler, could leave its record behind for good. Marked as unchecked, it made every page moved stop every worker core and had MWC read every threaded program's whole page table, though it had no threads. A record with no threads no longer holds anyone, and after a crash inside a call for a thread the record goes.
  - After a program's slot had grown, and until MWC had looked at it again, the same happened. Growing no longer does that, as the table MWC has is still right for the pages in it.
  - For any page, MWC searched every page table for it. Now a map with a bit for each page (128 KB of the RMA) says at once when no threaded program has it. For a 390 MB program that takes about 160 instructions, not 1.1 million.
  - On an ARMX6, with a 300 MB program: 14 to 19 microseconds a page, before and after its slot grew. 1.30 took 2,163 and 3,544. On a Pi 4: 83.
  - `*MWCInfo` counts both.
  - **An ended program's page table is given back** when the next program starts. A program that ends without MWC's exit handler (a UnixLib one can) left it for good: about 300 KB of the RMA for a 300 MB program.
  - Tests: `tests/pagemap`.
- **A slot that shrinks and then grows back to the same size could leave its threads with a table of the old pages (native builds),** if MWC was told while the program's memory was swapped out. Its threads could then have used memory that belonged to something else. Found in the review of the change above; it's in 1.27 too, and hasn't been seen to happen. MWC now makes a new table whatever the size, but never while RISC OS is changing some other area of memory.
- **i.MX6: the clock cap is 852 MHz by default again,** down from 948. In the web browser Strada, one WebGL page that loads the four cores and the GPU together gave supply dips at 948 (up to 16 in one load) and at 900 (25 in three), and none at 852 (a quarter of an hour of use, with the page loaded three times). Nothing crashed, but dips are what came before crashes at higher speeds. It costs speed: Octane is about 9% slower than at 948. `MWC$ClockCap` still changes it, and **if you set it yourself, your setting stays**: take out a `Set MWC$ClockCap 948` to get the new default. Test: `tests/dips/cap_test.py`.
- **`*MWCDoorbell on`** (native builds) could leave a thread's RISC OS call waiting, if it was made since the last clock tick, until something else rang core 0. Only that command, which is for tests, could do it. Found in a review of the Titanium port.
- **i.MX6: `*MWCVoltage` says more about supply dips.** It now counts those that came with the clock capped apart from the rest, with how many ticks were looked at in each case, and gives when the last came and the clock at the time. So you can see whether a lower cap would help. It's only a count: the cap works as before, and every program without MWC threads still runs uncapped.
- **MWCJobs' guide:** DDE C's `float` and `double` can be used in a job with Stuart Swales' apcs_softpcs library, with a list of what was tested (`tests/softfp`). There's a new example, `c.softfp`, with `BuildSoftFP` and `RunSoftFP`. It passes on the Pi 4 and the ARMX6.
- **`build.sh`** takes a date (`MWC_BUILD_DATE`), so a release can be built again exactly.
- **!Cores 0.6.4:** when MWC isn't loaded, the window says why: the modules aren't in `!Boot.Resources`, or they are but weren't loaded at start-up. It says what to copy.

## 1.27 beta (build 127, 28 Dec 2026)
The sixth beta: [`RELEASE-NOTES-1.27-beta.md`](RELEASE-NOTES-1.27-beta.md). The interface is unchanged (level 17). There was no 1.25 release (a trial, dropped); 1.26 was a test build with the first change below.
- **A page move that never ends no longer stops the worker cores for good (from Strada; native builds).** RISC OS says before it moves a page of memory, and again after, and MWC holds the threads that could touch it in between. If RISC OS crashes in the middle, the second message never comes. On 1.24 and earlier the threads it held, sometimes every program's, then didn't run again until a restart, and new ones could be made that never started. It happened once, on an ARMX6, as the video chip was given memory: RISC OS's list of pages was already wrong. Now MWC gives the move up after 3 seconds, once core 0 has left the SWI that was making it, and lets the threads go on. A program whose own memory may have moved stays stopped until it's next paged in and MWC has read its memory again. `*MWCInfo` says when a move hasn't ended, and how many were given up. **RISC OS itself has gone wrong by then, so save your work and restart.**
  - A new MWC also clears a hold an older one left.
  - New error 40 (&824428), for a program whose memory can't be read again yet.
- **RISC OS on Linux: a thread could still end for touching memory that another had just made ready,** if that memory allowed only some kinds of access. It tries again now. From a pull request by David Sharp. It tries at most 64 times running, so a real fault is still reported.
- **i.MX6: `MWC_CacheOp` 2 (invalidate) on core 0 for more than 256 MB** is refused before anything is done. It used to invalidate the L2 cache first, so data could be lost. No program is known to have done it. At the very top of the address space, an operation could go round for ever; it ends now.
- **`*MWCInfo`** has a new figure, "PSR not user mode's", on its callback line. It was meant to help find a rare "Illegal Instruction" on the ARMX6, but it also counts RISC OS's ordinary callbacks from its own code, so a big number there means nothing. It changes nothing.
- **Checked** by a second AI session that hadn't written the changes: four rounds, and the faults it found are mended. Tests: `tests/lostmove/` (30 checks in an emulator, and two programs for a real machine). Results: `results/b127/`.
- **Tested** on the Pi 4 and the ARMX6: a page move left unfinished, once with three threads busy and once with a page of a threaded program's own (all go on after 3.0 s; the second program's count is right); a slot that gives memory back; 30 of 30 FFmpeg encodes the same as on one core, on each; and on the ARMX6, Reel, with 895 pictures of a 900-picture 720p film shown and none skipped. Loaded over 1.24 on the ARMX6 that had met the real fault, its workers ran again without a restart (with the test build, 1.26). **Not seen:** RISC OS crashing in a page move with 1.27 already loaded.
- **RISC OS on Linux** was tested in QEMU: `rol/test/MWCL6` to `MWCL9`, and 16 kinds of good and bad access, which all gave the right result. Not on real hardware, and David Sharp's own case hasn't been run on it.
- **Speed:** the same as 1.24 ([`docs/BENCHMARKS.md`](docs/BENCHMARKS.md#127-against-124)).

## 1.24 beta (build 124, 26 Dec 2026)
The fifth beta: [`RELEASE-NOTES-1.24-beta.md`](RELEASE-NOTES-1.24-beta.md). The interface is unchanged (level 17). It has 1.22's changes and the fixes from a full review of 1.22. Every version's speed, side by side: [`docs/BENCHMARKS.md`](docs/BENCHMARKS.md).
- **A wake reaches the right program (from Strada).** Below 512 MB every program has its own memory at the same addresses, but MWC looked for sleepers by address alone. With two copies of a program running, a wake could go to the other copy's thread and the right one slept on. `MWC_FutexWake` now looks only at the waker's own task's threads there. Two copies at once lost about 1 wake a run on 1.21 and 1.22, and none in 13,000 (Pi 4) and 12,000 (ARMX6) on 1.24.
- **Suspending a running thread takes 1.7 µs on a Pi 4 and 2.2 on an ARMX6,** not half a millisecond: its core is told, instead of finding out at its next tick. A garbage collector does this to every thread.
- **`MWC_Kill` of one thread** waits for that thread alone. It waited for every core to be idle, so another busy thread cost 125 ms and gave an error.
- **Big code syncs stop for interrupts,** as a worker's cache cleans already did. A worker syncing 1 MB of code kept interrupts off for 5.1 ms on the ARMX6. That was over the 5 ms `MWC_CacheOp` 4 waits, so it failed with &824410 (201 of 300 calls in the test; none now), and a program that had drawn through it fell back to a slower clean.
- **`OS_SynchroniseCodeAreas` without a range** now cleans every core's L1 cache, not only the caller's: code written by another core could be missed. It costs more: 16 µs, from 1.5, on a Pi 4 and 65, from 18, on an ARMX6. Give a range.
- **`MWC_CacheOp` accepts all of a program's memory.** Memory not touched since the last `Wimp_Poll`, or only just added to the slot, gave error 21.
- **A conditional `MWC_CacheOp` or code sync** that stopped part way for an interrupt could be left unfinished. It carries on now.
- **The program's exit handler** is found and put back when &8000 isn't mapped in, and `*RMKill MWC` can't slip through under a live program for the same reason.
- **A slot that shrinks:** what the threads had written to the pages it lost is cleaned out of the caches.
- **An upgrade that runs out of memory** no longer leaves every worker thread held.
- **ARMX6:** a doorbell can't be missed as a worker goes to sleep. The benchmark shows no difference.
- **RISC OS on Linux** (`rol/src/README.md`): most of the native faults aren't there, but these were:
  - two threads that touched a new dynamic area at the same moment: one could end for it (44 times in 300 rounds on 1.21, none in 3,200 on 1.24);
  - memory made after a program's threads could be taken for a file on a disc with the same number, and fault;
  - `*RMKill MWC` went ahead under a live program. It's refused now;
  - a code sync without a range missed dynamic areas. It goes to core 0 now. Found by reading; the emulator can't show it.

  Tested in QEMU: `rol/test/MWCL6` to `MWCL9`, MWCTest48 and 49, and MWCJobs. Not yet on real hardware, nor with Strada.
- **Tested** the native builds in an emulator (`tests/fixes124`) and on the Pi 4 and the ARMX6: MWCTest44, 46, 49 and 52, `OS_Exit`, `jointest`, `StartFlt`, MWCJobs, and a slot growing and shrinking for 125 s with no wrong words. The changes were checked twice by a second AI session that hadn't written them; the two faults it found are mended. **Strada** ran on both machines with four tabs, a task each: no hangs or faults, and 4,320 of 4,346 pictures of a video shown on the Pi 4. **Reel** on the ARMX6 showed 842 of 842 pictures of a 720p film decoded on the workers, every one with the hardware decoder, and 835 of 845 with another program touching 32 MB every three seconds. Results: `results/b124/`, `results/progress/`.

## 1.22 (build 122, 25 Dec 2026): a test build, not released
- **A big slot that grows holds up the desktop far less (from Strada).** Each time a slot grew, MWC touched every page of it, and RISC OS mapped them all out again at the next `Wimp_Poll`. MWC now reads the pages from the kernel's own list. The longest poll while a slot grew 4 MB at a time: 7,009 to 280 ms on the ARMX6 (198 MB), and 248 to 279 down to 17 to 33 ms on the Pi 4 (66 MB).
- **A program that gives slot memory back no longer crashes.** On 1.21 and earlier it could, once it had used MWC threads, and even after they had all ended: taking memory and then giving it back, or giving some back twice, was enough. MWC read through the whole slot while RISC OS was part way through taking pages away. With threads running it crashed within seconds, 3 times in 3, on the Pi 4. Test: `tests/capture/slotback.c`, on the Pi 4 and the ARMX6: 1.21 fails, 1.24 passes.
- **Advice for programs:** keep what core 0 touches between two polls to about 32 MB. RISC OS maps those pages out at the poll.
- 1.23 was an experiment on the ARMX6, and isn't in 1.24. Results: `results/b122/`.

## 1.21 beta (build 121, 25 Dec 2026)
The fourth beta: [`RELEASE-NOTES-1.21-beta.md`](RELEASE-NOTES-1.21-beta.md). The interface is unchanged (level 17).
- **A late abort no longer stops the wrong thread.** The processor reports some refused memory accesses late (an asynchronous external abort). MWC's own code runs with these held off, so one that came while a core was idle or in MWC was taken by the next thread to start there, and ended it. MWC now looks as a thread leaves a core, as the core idles and before a thread starts, and takes it itself.
- **`*MWCInfo`** lists them by core, with the last thread there, and names one that stops a running thread as a "late abort". The refused access itself is still lost.
- **A faulted thread's state is 5 before its task's fault word is written** (from UnixLib). Core 0 could see the word first, look, and find no fault, and a program linked with UnixLib before 5.0.3.18 then never heard of it.
- **RISC OS on Linux:** the same order for a fault, and `MWC_ThreadFree` waits for it. A thread stopped at a SWI from Thumb code now tells its task too.
- **A late abort as a core enters MWC** (the first instructions of a SWI or an undefined instruction, before they're held off) stopped that core for good. Now it's noted too. An old fault, found by the review and shown in QEMU.
- **`MWC_CacheOp` 4 after a reload:** the first one could take the last load's answers for its own, and say the caches were clean when they weren't (1.20; found by the review). It also puts CSSELR back as it was.
- **`MWC_ThreadFree`** waits for the scheduler's lock, so a thread's record can't go while its worker is still finishing with it. The gap was very short, and it wasn't seen to go wrong.
- **Tested** in QEMU with an abort made pending (`tests/late`): 1.20 ends the new thread, 1.21 runs it. On the Pi 4 and the ARMX6, MWCTest44, 46, 49, 52 and 53 (new), `OS_Exit`, `jointest` and MWCJobs pass, and UnixLib's `StartFlt` (600 threads that fault at once, all reported). About 1% slower in `jointest` on the Pi 4. The RISC OS on Linux build passes `OS_Exit`, MWCTest48, 49 and MWCJobs in QEMU. The code new since 1.19 has been reviewed by a second AI session that hadn't written it, and what it found is mended. Results: `results/b121/`.

## 1.20 beta (build 120, 24 Dec 2026)
The third beta: [`RELEASE-NOTES-1.20-beta.md`](RELEASE-NOTES-1.20-beta.md). Interface level 17.
- **`MWC_CacheOp` 4 (level 17):** cleans every core's L1 data cache at once, on core 0's request. It's for a driver that then uses RISC OS's whole-cache clean, which leaves out the worker cores' L1s. It takes 66 µs on the ARMX6, where cleaning a 1920 x 1080 frame by address takes about 7 ms. With it, EtnaRender 0.39 shows a whole 1920 x 1080 frame in 4.3 ms, against 11.7 with MWC 1.18, with the right pixels both ways.
- **The i.MX6's L2:** `MWC_CacheOp` 0 to 2 wait for a whole-cache clean that's running on core 0, and do a page again if one began meanwhile. The L2 cache controller mustn't be given both at once. It wasn't seen to fail. RISC OS can still begin one in the middle of a page.
- **RISC OS on Linux:** the new version number and level. `MWC_CacheOp` 4 has nothing to do there.
- **`*MWCInfo`** shows how often the L1s were cleaned, and the longest time.
- **ARMX6 restart:** a warm restart with 1.18 didn't come back, so 1.18's change for this isn't a cure, and 1.20 has the same code. Keep switching off and on.
- **Developer guide:** how to hand a short job to a worker without losing the time to the Wimp, from Strada's measurements.
- **Tested** on the Pi 4 and the ARMX6: MWCTest52 (new), 44, 46, 49, `OS_Exit`, `jointest` and MWCJobs, and MWCTest22a on the ARMX6. The beta's `LoadMWC` loads the right module on each, and on RISC OS on Linux in the emulator, where `OS_Exit`, MWCTest48 and 49 and MWCJobs' tests pass. Results: `results/b120/`.

## 1.19 beta (build 119, 23 Dec 2026)
The second beta: [`RELEASE-NOTES-1.19-beta.md`](RELEASE-NOTES-1.19-beta.md). The interface is unchanged (level 16).
- **Long SWIs from a worker no longer stop the desktop (native builds).** Core 0 gives forwarded SWIs at most 40% of each 10 ms. A SWI that took longer than that ended in a new window, so the thread's next one was served at once, and core 0's own program never ran: a worker reading a file 256 KB (Pi 4) or 1 MB (ARMX6) at a time stopped the desktop until it had finished. Core 0 now rests from serving after a long one, for a quarter of the time it took (2.5 to 10 ms).
- **Faster when nothing else is happening (native builds).** The rest ends as soon as every task is idle. A worker reading 64 KB at a time while its program only polls went from 12.5 to 18.1 MB/s on the Pi 4, and from 18.6 to 34.9 on the ARMX6. A program that is busy, or sleeps in `Wimp_PollIdle`, sees no change. `*MWCInfo` counts these ("ended early, core 0 idle").
- **`OS_Exit`, `OS_ExitAndDie` and `OS_LeaveOS` from a worker are refused (native builds),** as they are on RISC OS on Linux since 1.18: error &824411, or without the X bit the thread ends. Before, they ended whichever program core 0 was running at that moment.
- **The Pi 4 build refuses to load on a Pi 2, Pi 3 or Zero 2,** and on a board that isn't a Raspberry Pi (errors 39 and 38). 1.18 didn't check. The source has the start of support for the Pi 2 and 3, which has never been run on one; `--defsym PI3TEST=1` lets such a build load.
- **RISC OS on Linux:** the new version number only.
- **!Cores 0.6.3** (below) is in the beta's zip.
- **Documents:** reading files, with measurements, in the developer guide.
- **Tested** on a Pi 4 and an ARMX6: file reading from a worker at five block sizes, `OS_Exit` from a worker, and `pthread_join` 540,628 and 280,704 times in a minute with UnixLib 5.0.3.17-rc4. Reel and Strada ran on the ARMX6 and OpenTTD on the Pi 4 with the first 1.19 build, which had the file reading change but not the `OS_Exit` and Pi 2 and 3 ones. Results: `results/b119/`; programs: `tests/io/`, `tests/exit/`. The beta's own modules then passed MWCTest44, 46 and 49, the `OS_Exit` test and MWCJobs' self-test on both machines, and so did UnixLib 5.0.3.17's tests of `pthread_join`, `poll`, `select` and `sigsuspend`. In the emulator, the release zip's `LoadMWC` loads the RISC OS on Linux build, and MWCTest48 and 49, the `OS_Exit` test and MWCJobs' tests pass.
- **MWCTest48 and 49** no longer use `MRS CPSR`, which can stop a worker thread on current RISC OS on Linux (see the release notes).

## !Cores 0.6.3 (23 Dec 2026)
- **Up to 16 cores,** where it showed five. RISC OS on Linux uses all the cores Linux has but one for its threads. With more than four cores the Resources tab gives each a small card, four to a row.
- **The Resources tab** scrolls only the cores' cards, and only when they don't all fit. MWC's counts and the memory bar stay at the bottom.
- **RISC OS on Linux:** a thread that moved to another core could show as using several hundred per cent of it.
- **Tested** in the emulator (QEMU) with 4, 8 and 16 cores, and on a Pi 4.

## 1.18 beta (22 Dec 2026)
The first beta release: [`RELEASE-NOTES-1.18-beta.md`](RELEASE-NOTES-1.18-beta.md). The modules are 1.18's, with the copyright added to their help text (`*Help MWC`). The i.MX6 module's default clock cap has changed as well.
- **MWCJobs**, a library for programs without UnixLib: DDE C, GCC C and BBC BASIC (`jobs/MWCJobs`, with a [developer guide](jobs/MWCJobs/Guide.md)). It runs a function over many items on every worker core, and on core 0 without MWC. In a job: locks (`mwcj_lock`), SWIs (`mwcj_swi`), and VFP with a context for core 0 (`mwcj_vfp`). DDE programs can link with a ready-made library, `o.MWCJobsLib`. It uses the SWIs MWC already has.
- **Tested:** its self-tests and examples pass on the Pi 4, the ARMX6 and RISC OS on Linux (QEMU, with and without MWC). Its demos run 3.0 times as fast on three worker cores as on one, on both machines.
- **!Cores 0.6.2:** the icon bar menu has About, with the version, copyright and licence.
- **Copyright:** in the modules, the MWCJobs library and programs, the pictures (art/stamp.py) and the test scripts, as it already was in the sources and documents.
- **Developer guide** rewritten as one full guide, with two complete example programs (`docs/examples`), and a clear warning wherever users look: only one multicore module may run at a time.
- **Guide for AI coding agents** (`docs/AI-GUIDE.md`, `AGENTS.md`), with a checker for the one-core rule (`docs/examples/check-single-core-safe.sh`). Its pthreads recipe was run in the emulator with and without MWC.
- **README:** screenshots and a benchmark table and chart.
- **Documents** brought up to 1.18, with new diagrams and full-size pictures.
- **The i.MX6's clock cap is 948 MHz by default,** up from 852. In four 15-minute 0 A.D. fights at 948 there were no supply dips; at 996 there were still some (64 to 83 in a day). The beta's own module ran a 17-minute game, about 3 minutes of it heavy fighting, with no dips, and passes MWCJobs' tests. `MWC$ClockCap` changes the speed. The README explains why, and how to choose.

## 1.18 (build 118, 22 Dec 2026)
Fixes and speed-ups from a full review of 1.17. The interface is unchanged (level 16).
- **Speed, native builds:**
  - **A higher-priority thread starts at once.** If every worker is busy when it becomes ready, a worker running a lower one is stopped for it, instead of at the end of its slice.
  - **A timed wait no longer slows every worker's tick.** The tick takes the long way only once a deadline has passed.
  - **Idle i.MX6 workers tick every 10 ms** after about a second with nothing to do, not every 1 ms. New work wakes them at once.
  - **`MWC_CacheOp` on the i.MX6** cleans the L1 and L2 in 64 KB pieces.
  - **Programs that never set a priority** skip the priority search.
- **Fixes, native builds:**
  - **Forwarded SWIs return their C flag,** and get the caller's flags. On 1.17, OS_BGet on a worker gave C wrong both for a byte and at the end of a file.
  - **`MWC_FutexWake`** of 1 to 4 threads wakes the highest priority, then the longest asleep. It could pass over the longest sleeper again and again.
  - **`*RMKill MWC` that is refused changes nothing.** It used to undo the clock cap and other settings first.
  - **A program that ends inside a forwarded SWI** no longer leaves MWC thinking the SWI is still running, or a GPU wait's handler shut out.
  - **Threads that ended but were never freed** are freed with their task.
  - **`*MWCVoltage`** (i.MX6) is undone at unload, and no longer adds a step each time the clock cap goes on and off.
  - **Reloading the same build** clears the last load's `*MWCDoorbell off`.
- **i.MX6 restart:** cores 1 to 3 leave coherency, say so in the reset controller and are held in reset; the clock, regulators and L2 prefetch go back to the ROM's settings. **Not yet tested by a warm restart:** until it is, power-cycle the board.
- **RISC OS on Linux:** suspend after resume, kill during a SWI, thread exit, priority, SWIs that never return, OS_WriteS and a second program in the same task are fixed: see `rol/src/README.md`.
- **!Cores 0.6.1:** a list that shrank while scrolled, or a tab change then, ended the program; fixed. Windows size freely. Only the rows in view are drawn.
- **USB (native builds):** both machines' desktops stopped in the same second on 22 Dec, inside USBDriver (`Multicore/usbdriver-freeze-22dec`). Nothing in MWC explains it, but two weak spots found on the way are closed:
  - **File SWIs wait while USBDriver waits.** USBDriver resets ports and waits for transfers inside its own callback, and lets MWC's callback run there. A thread's file SWI served at that point could need a USB disc, which needs USBDriver. OS_File, Args, BGet, BPut, GBPB, Find, FSControl, OS_CLI and OS_Module now stay queued until the next tick finds USBDriver done; every other SWI is served as before. `*MWCInfo` counts them ("file calls left while USB waited").
  - **A core that starts late** no longer runs in memory already given back (it's `PCI_RAMAlloc`'s, the pool USB's transfers use): if a core doesn't answer, that memory stays claimed.
- **Tested (`results/b118`):**
  - **Wake-up delay of a higher-priority thread, every worker busy (MWCTest48):** Pi 4 775 µs on average on 1.17, 1.6 µs on 1.18 (longest 1,000 → 2.4 µs). ARMX6 422 → 3.7 µs (longest 822 → 6.1 µs).
  - **`MWC_CacheOp`, 4 MB, clean and invalidate, on the ARMX6:** 19.3 → 11.2 ms.
  - **Busy threads' speed is unchanged** (within 1%), and so are the priority shares (MWCTest47: 78/11/11% on the Pi 4, 76/12/12% on the ARMX6).
  - **Thread control (MWCTest49):** PASS on both and on RISC OS on Linux; there, three runs of 20,000 suspensions as well. 1.17 fails it on RISC OS on Linux.
  - **File SWIs held (MWCTest51):** PASS on both: 0 file reads served in a second of "USB waiting", other SWIs at full speed (46,000 a second on the Pi 4). It names its own code as USBDriver's: a real USB change hasn't been timed. In a TaskWindow a few file reads are served in other tasks' turns, which is right, and the test then says FAIL: run it alone.
  - **Heavy mix (MWCTest44, then 46):** PASS on both, 0 wrong. Pi 4 18.7 M JIT blocks and 203,397 page moves; ARMX6 2.75 M and 231,080.
  - **!Cores 0.6.1 on the ARMX6:** scrolled lists, tab changes and a list shrinking to nothing, the priority menu and the details window.
- **Installed for boot on the Pi 4 and the ARMX6.** 1.17 is kept as `!Cores.MWC117`, !Cores 0.6 as `RunImage06`.
- **Review:** two independent reviews, one of each build. Their findings are fixed. The USB changes came after them.

## 1.17 (build 117, 21 Dec 2026): interface level 16
- **Thread priority.** New SWI `MWC_SetPriority` (chunk + 28): r0 = a thread handle, or 0 for the calling aux thread; r1 = -16 to 15, or &80000000 to read only; returns the old priority. 0 is normal, every thread starts at 0, and a new thread doesn't inherit its maker's. Error 37 (`&824425`) for a priority out of range. `MWC$Level` is 16. Details in [INTERFACE.md](INTERFACE.md), "Level 16".
- **Native builds:**
  - **What a worker runs:** the highest-priority ready thread. A lower one passed over 16 times runs once, so nothing starves.
  - **Cost:** one pass over the queue finds the top priority, at the scheduler lock already held. There's no priority inheritance.
- **RISC OS on Linux:**
  - **Priority becomes the Linux thread's nice value,** 4 nice steps a priority step. Linux shares by weight, so it isn't strict.
  - **Above 0 needs CAP_SYS_NICE or RLIMIT_NICE.** Without them the thread runs at normal.
  - **A thread setting its own priority is answered on the worker.**
  - **A serve nested inside another** (a callback during a forwarded SWI) no longer loses the outer thread's "serving" word.
- **!Cores 0.6:**
  - **Threads tab:** a Prio column, and Menu on a thread sets High (+8), Above normal (+4), Normal, Below normal (-4) or Low (-8).
  - **Tasks tab:** clicking a task opens its details: handle, memory, CPU on core 0 and the workers, polls, its threads (with priority) and the dynamic areas named like it. RISC OS doesn't record which task opened a file, so open files can't be shown.
  - **Tasks, Threads and Memory tabs:** the heading (and the memory bar) stay still while the list scrolls in its own pane.
- **Tested (`results/b117`):**
  - **Pi 4:** MWCTest47 PASS. Nine busy threads on 3 workers, three each at +1, 0 and -1: 78.1% / 11.0% / 10.9% of the time. Then 0 against -1 alone: 86.4% / 13.6%. Every value from -16 to 15 sets and reads back.
  - **Pi 4, earlier build of 1.17 (same scheduler):** the MWCTest44+46 mix passed, with 20.0 M JIT blocks and 44,269 page moves, 0 wrong.
  - **Pi 4, !Cores 0.6:** set a running thread to +8 from the menu; it went from queued to running 84%.
  - **RISC OS on Linux (QEMU, 2 workers):** every value sets and reads back. Shares were +1 / 0 / -1 = 38.6% / 43.8% / 17.6% (+1 has no effect without the right to lower nice), then 0 against -1 = 69.8% / 30.2%. MWCTest47's strict thresholds are for the native scheduler, so it reports FAIL there, as expected.
  - **ARMX6 (release build):** MWCTest47 PASS. +1/0/-1 got 76.0% / 12.0% / 12.0%; then 0 against -1 got 86.4% / 13.6%. Every value sets and reads back.
- **Installed for boot on the Pi 4 and the ARMX6** (`!Cores` 0.6, `LoadMWC` now `RMEnsure MWC 1.17`). 1.16 is kept as `!Cores.MWC116`, and the ARMX6's full-line-of-zeros experiment as `!Cores.MWC117flz`.
- **Review:** an independent review of the native scheduler change found no correctness problems. The fixes it led to: 0 from core 0 now gives error 11 rather than 8, and the docs now cover non-inheritance and the lack of priority inheritance.

## 1.16 (build 116, 20 Dec 2026)
- **One install for every machine.** `!Cores` now carries all three modules in `!Cores.Modules` (`iMX6`, `Pi4`, `Linux`), and `!Cores.LoadMWC` loads the one that fits. A single PreDesk file (`cores/PreDesk-MWC`) runs it from `<Boot$Dir>.^.Utilities.!Cores`, so the same `!Cores` and the same boot line serve a Pi 4, an i.MX6 board and RISC OS on Linux.
- **Each module checks the machine before touching any hardware,** and refuses with an error on one that isn't its own:
  - **native builds:** refuse on RISC OS on Linux (its IXSupport module is there: error 35);
  - **A9 build:** besides the Cortex-A9 check, it now needs the i.MX6's private memory region (CBAR `&00A00000`) and then the chip's own ID (CCM_ANALOG DIGPROG `&63` Quad/Dual or `&61` DualLite/Solo), before it writes the EPIT2, GPT or SRC. Another Cortex-A9 board gets error 36 instead of writes to unknown hardware;
  - **RISC OS on Linux build:** looks for IXSupport first, so on native hardware it refuses without reading any fixed address.
- **Tested:**
  - **ARMX6:** the Linux and Pi 4 modules refused; `LoadMWC` loaded the A9 build; mix test PASS, 0 wrong JIT blocks.
  - **Pi 4:** the Linux and A9 modules refused; `LoadMWC` loaded the Pi build; mix test PASS, 49,580 page moves, 0 wrong.
  - **RISC OS on Linux (QEMU, 3 cores):** both native modules refused; `LoadMWC` loaded the ROL build; fres PASS (`results/b116`).
- **No change to the interface** (level 15) or to the threads themselves.

## 1.15 (builds 113–115, 20 Dec 2026)
- **i.MX6: the L2 cache's data prefetch is turned on at load.** ROOL's HAL leaves the L2C-310's Prefetch Control at 0, with no prefetch. So every L1 miss waited out the whole DRAM latency, about 200 ns per 32-byte line. Linux turns prefetch on for the i.MX6 (`imx_init_l2cache`).
  - **What MWC sets:** `&1000000F`, data prefetch with offset 15. Instruction prefetch stays off: it added nothing measurable, and it was on in the one unexplained JIT failure. Double linefill stays off too (erratum 752271 on the i.MX6Q's r3p1).
  - **Opting out:** `MWC$L2Prefetch off` (or 0) set before loading leaves prefetch off, and turns MWC's own earlier setting back to 0. The setting is kept at unload.
  - **ARMX6 bandwidth on core 0** (MB/s, 16 MB buffers): read 139 → 393, write 166 → 232, copy 73 → 112. Cache-resident speed is unchanged. The memory-stream thread in MWCTest44 did 454 → about 740 rounds.
  - **Soak:** 6 MWCTest44/46 mix runs and 2 MWCTest46-alone runs, with 0 wrong blocks or words. A 7-minute 0 A.D. fight (RunT7) ended normally with 0 thread faults.
- **Real programs, prefetch off against on** (ARMX6, one run each, 20 Dec):
  - **0 A.D.** (the same fight, 72 five-second intervals): render time per frame 222.7 → 193.2 ms mean, 140.1 → 115.4 ms median; simulation 112.9 → 109.3 ms; median fps 2.9 → 3.3, mean flat (5.4 → 5.2). The GPU now limits more.
  - **Strada, Octane 2.0:** 1,093 → 1,107 (+1.3%, within run-to-run noise). Octane mostly runs from the caches.
- **`*MWCL2Prefetch [<hex>]`** (A9 build): shows or sets the L2C-310's Prefetch Control, and always clears the double-linefill bits.
- **`*MWCInfo` (A9)** shows the L2C-310's ID, control, AUX_CTRL, prefetch and power registers, and the prefetch value at load and after MWC's setting.
- **Installed on the ARMX6** (`$.Utilities.!Cores.MWC`, PreDesk `RMEnsure MWC 1.15`); 1.12 kept as `MWC112`. The Pi 4's boot copy stays 1.12: the Pi build changes only its version, and `*MWCL2Prefetch` refuses there.

## 1.12 (build 112, 20 Dec 2026)
- **Faster narrowed page moves (all builds).** pmv_class, which finds the tasks whose private tables map the moving pages, now works out the pages' physical addresses and their lowest and highest once, and turns away most table entries with one range test. Its result is the same as before.
  - **On the ARMX6** (MWCTest44's JIT threads beside MWCTest46's page moves, the same mix on both builds): pmv_class takes 245 µs per narrowed move against 1.09's 463 µs.
  - **In the same 30 s:** 23,675 page moves against 17,493, and 2.92 M JIT blocks against 2.65 M. Both tests pass.
  - **The hold per move** (Unsafe to Safe, threads stopped) is about the same in this mix, 298 µs against 287 µs. Cleaning at Unsafe is shorter and the Safe re-clean longer.
- **i.MX6: a faster exit clean.** When a threaded task's threads end, its slot's pages were cleaned out of the caches a line at a time, the L2C-310 included.
  - **For slots of more than 256 pages:** MWC now cleans the L1s by address, then the whole L2 by way, once. Every worker is held and core 0's IRQs are off meanwhile, so no other L2 operation can overlap it.
  - **It needs the L2C-310 at r3p1 or later.** Erratum 727915 is r2p0–r3p0; the ARMX6's controller is r3p1-50rel0 (`&410000C7`).
  - **Under load:** 4,008 pages took 86 ms with 1.09 and 57 ms with 1.12, with IRQs off for at most 2.2 ms. `*MWCInfo` shows the count and the longest time.
- **i.MX6: a failed relock when giving the cap back is counted.** If the PLL doesn't lock back at full speed, the CPU stays at the cap's clock. That is safe, but it was silent. `*MWCInfo` now shows "PLL lock failures capping N, giving back M".
- **Layout checks:** `.if`/`.error` checks at assembly time keep each block's fields (MW, MW_EXT, D2, T, HB, SC, TK) inside the block. The unused `HB_VEN` is gone.
- **Tested on the ARMX6** with the mix test above. 1.11's changes were tested too:
  - each worker received about 4,000 doorbells written straight to the GIC;
  - the slice followed the clock: measured at load as 166,300 or 505,000 ticks a ms, 510,000 at 1,020 MHz.
- **On the Pi 4** (the same mix, 20 Dec, both PASS): pmv_class takes 60 µs per narrowed move against 1.09's 94 µs. In the same 30 s: 48,546 page moves against 42,939, and 23.5 M JIT blocks against 20.2 M. The hold per move is 36 µs against 37 µs.
- **Installed in both boot sequences (20 Dec):**
  - **ARMX6:** a new `$.Utilities.!Cores` holding the A9 build, and `!BOOT.Choices.Boot.PreDesk.MWC`. Before this the ARMX6 didn't load MWC at boot, so its clock stopped whenever it idled.
  - **Pi 4:** `$.Utilities.!Cores.MWC` (1.06 kept as `MWC106`), and PreDesk's `RMEnsure MWC 1.12`.
- **The i.MX6 clock (1.10), seen again:** after a restart without MWC, the ARMX6's clock stood at 22:30 from 19 Dec 22:30 until 20 Dec 07:34. Loading MWC set the GPT's WAITEN and it kept time again at once.

## 1.11 (build 111, 19 Dec 2026)
- **i.MX6: time slices follow the CPU clock.** Each worker's slice is counted on its Cortex-A9 private timer, which runs at half the CPU clock. Its length was measured once at load, so it was 1 ms only at the load's speed: under the 852 MHz cap after loading at 1,020 MHz it was about 1.2 ms, and up to 2.5x off at Portable's idle speed. Core 0's 2 cs tick now works out the CPU clock from the CCM (PLL_ARM or the step clock, then ARM_PODF) and, once two ticks agree, gives every worker the new ticks per ms. `*MWCInfo` shows the CPU clock, the slice, the figure measured at load, and how often it changed.
- **i.MX6: doorbells go straight to the GIC.** Since build 75, MWC rang cores through the HAL's doorbell device, because build 65's own GICD_SGIR write never arrived. The reason: the HAL puts every interrupt in group 1 (IRQ) and RISC OS runs in the secure state, so the write needs NSATT (bit 15). The HAL's DBell_Ring writes twice, without it and then with it. MWC now writes once, `(cores << 16) | &8000`, after a DSB, saving a HAL call on every wake-up. The PreReset ring of cores 1–3, which had the same missing bit, now arrives.
- **Pi 4 and RISC OS on Linux:** no change apart from the version.

## 1.10 (build 110, 19 Dec 2026)
- **i.MX6: RISC OS's clock keeps counting while the machine idles.** ROOL's HAL_iMx6 uses the GPT as timer 0 (the centisecond tick, OS_ReadMonotonicTime, the time of day and the HAL counter). It never sets GPT_CR's WAITEN (bit 3), and it leaves CCM_CLPCR's low-power mode at its reset value, WAIT. So whenever every core was in WFI the SoC entered WAIT mode and the GPT stopped, and the clock lost the time the machine was idle. This is ROOL ticket #526, "iMx6 counter slow"; the ARMX6 was 46 s behind the Mac on 19 Dec.
  - **What changes:** the A9 build sets GPT_CR WAITEN at load, with IRQs off because the HAL's tick handler rewrites GPT_CR too. Linux's GPT driver sets the same bit. It is kept at unload.
  - **`*MWCInfo`** shows GPT_CR before and after. On the ARMX6: `&1C0001C1 -> &1C0001C9`. The `&1C000000` output-mode bits come from a typo in the HAL's Timer_Init (`bic v2, v1, #1` should be `v2`), which builds GPT_CR from a stale register.
  - **Not fixed by MWC** (reported for the ROOL ticket): that typo; the GPT period being OCR1 + 1 counts; CLKSRC 7, which the manual lists as reserved.
  - **Pi 4 and RISC OS on Linux:** no change apart from the version.

## 1.09 (build 109, 19 Dec 2026)
- **Page-move holds are 4–45x shorter, and narrowed holds are on by default.**

  | MWCTest46, narrowed hold per move | 1.08 | 1.09 |
  |---|---|---|
  | Pi 4 | 893 µs | **20 µs** |
  | ARMX6 | 390 µs | **99 µs** |

  - **Doorbells stop threads at once.** A held thread used to keep running until its next 1 ms slice tick, and that wait was 92% of a Pi hold.
    - `wait_idle` now rings HALDevice_DBellRing for the cores running a thread it waits for. That covers narrowed holds and a task's own threads (kills, exits), not full holds of every worker.
    - The worker takes its doorbell on both platforms. On the Pi it calls HALDevice_ClearIRQ first, because the Pi's doorbell device is the BCM2836 mailbox type, which is level-triggered. Its number comes from GetIRQ(core), with bit 31 stripped.
    - If a hold, park, table drop, new table generation, kill or suspend applies to the running thread, the worker preempts it as its tick would. Other doorbells (new work) leave it running.
    - Full holds don't ring. Ringing every core for every move starved unrelated threads: on the ARMX6, thread work fell 10x in MWCTest46's default mode.
  - **Narrowed moves patch only the private-table entries that map the pages.** `pmv_class` records them (up to 16; more means a full walk). Safe checks each entry still maps the old page, and that the after block's address is its page's (OS_Memory). It then rewrites them and invalidates the TLBs by broadcast.
    - The full table walk and `bump_gen` are gone from those moves, so threads of other tasks aren't preempted any more. pages_safe went from 49–125 µs to ~0.
    - If a task's table is freed mid-move (`free_task`), the list is dropped, so Safe walks the tables that remain.
  - **The cache clean (1.08) skips pages no private table maps.** In narrow mode that halves it; for free-pool pages, `pmv_class`'s found mask is used.
  - **Narrowed holds are on by default.** 1.08 fixed the stale data that kept them off. `MWC$PageHold all` (anything not "narrow...") holds every worker for every move, as 1.07 did.
- **`*MWCInfo` timers** for page moves:
  - the clean at Unsafe and again at Safe;
  - narrowed holds in total and the longest;
  - `pmv_class`, waiting for threads, and pages_safe;
  - moves patched from the list;
  - doorbells rung, and the doorbell device ID;
  - the task-exit clean.
- **Results with system lazy task swapping on (all PASS):**

  | Test | Pi 4 | ARMX6 |
  |---|---|---|
  | MWCTest46, every 1.09 build (narrowed and full holds) | 18 of 18 runs | 17 of 17 runs |
  | MWCTest46, final build, default settings (now narrowed) | Core-0 move cycles in 30 s: 14,050 (1.07 default) → 152,300. Thread sweeps: 2.39 M → 2.22 M. | Core-0 move cycles: 25,400 → 91,400. Thread sweeps: 539 k → 527 k. |
  | MWCTest40 | PASS | PASS |
  | MWCTest44 (60 s) | 28.3 M JIT blocks, 0 wrong | 3.3 M JIT blocks, 0 wrong |

  - filet2 on the Pi: 1.07 13,090 reads in 10 s (mean of 4), 1.09 13,700 (mean of 5). The runs spread from 11,800 to 18,100, so there's no measurable difference.
- **Measured, and left out:**
  - dropping the Safe re-clean (it costs 1–13 µs a page);
  - a whole-cache exit clean (the per-page one is 3.9 ms on the Pi and 37 ms on the ARMX6 per 16 MB).
- **Next:** `pmv_class` (it searches every private table on core 0 before each narrowed move) is now the largest cost: 32 µs on the Pi and 165 µs on the ARMX6.
- **Reviews:** Opus, three passes. Their fixes are in:
  - bit 31 on GetIRQ;
  - kills and suspends preempted;
  - stack alignment;
  - ClearIRQ for the mailbox doorbell;
  - free_task invalidating the patch list;
  - the OS_Memory cross-check.
- **Layout:**
  - `MW_SIZE` is 6144.
  - `EX_*` fields 76–327.
  - The worker code changed: the doorbell path in `v_irq`, and doorbell IRQEN on the Pi. So loading over 1.07 or 1.08 moves the workers to a new block.

## 1.08 (build 108, 19 Dec 2026)
- **Page moves no longer lose or mix up the threads' data.** This was a pre-existing bug, also in 1.06 and in 1.07's default hold.
  - **Cause, from the kernel source:**
    - With lazy task swapping on, a slot page core 0 has not touched since its task was paged in has the CAM address 'Nowhere' (&1000). The workers still map it cacheably through MWC's private tables.
    - The kernel copies such a page through uncacheable temporary mappings (`ReplacePage_BothUnmapped`). It then skips the cache clean ("No need to clean if the page isn't mapped in", ChangeDyn).
    - So a thread's last writes, still in a worker's cache, were missing from the copy, or written back later over the page's next owner. Stale lines of a page freed that way were read through its next mapping.
    - MWCTest46 showed both: a moved page holding its own thread's data about one slice old, or another thread's data. 1.07 failed about 1 run in 8 with the default hold, and about 1 in 4 (Pi) or 1 in 2 (ARMX6) with `MWC$PageHold narrow`.
  - **Fix:** once the threads are held at Service_PagesUnsafe, core 0 cleans and invalidates each moving page that isn't the kernel's own (from 512 MB up), to the point of coherency.
    - It maps the physical page cacheably at a 4K scratch page of MWC's own, with IRQs off, marked XN.
    - It runs DCCIMVAC over the page, which is broadcast to every core, and then TLBIMVAAIS.
    - On the ARMX6 it also cleans and invalidates the L2C-310 by physical address.
  - **It also cleans:**
    - the old pages again at Service_PagesSafe, before the workers go on, for lines a held worker fetched speculatively;
    - every 4K page a threaded task's private table maps, when its threads end (`free_task`), because frees raise no PagesUnsafe.
  - Lazy task swapping stays on, so there's no core-0 cost on Wimp task switches.
  - `*MWCInfo` shows the pages cleaned (and how many were at 'Nowhere'), cleaned again at Safe, and cleaned as threads ended. It also shows core 0's ACTLR, and on the ARMX6 the SCU diagnostic register.
- **Results.** MWCTest46 in a TaskWindow, system lazy task swapping on:

  | | ARMX6 | Pi 4 |
  |---|---|---|
  | Narrow | 8 of 8 pass | 7 of 7 pass |
  | Default | 12 of 12 pass | 4 of 4 pass |
  | MWCTest40 | PASS | PASS |

  - In 4 ARMX6 narrow runs, 194,866 moved pages were at 'Nowhere', all cleaned.
  - **Cost:**
    - Pi default: thread sweeps -5% and moves -1.4% against 1.07.
    - ARMX6 narrow: about 10 sweeps per move against 23, from the clean, including PL310 line operations, while threads are held.
    - Ordinary thread and SWI paths are unchanged.
    - At a threaded task's end: an estimated ~30 ms (Pi) / ~100 ms (ARMX6) per 16 MB of slot.
- **Tried and dropped during the investigation:**
  - suspending lazy task swapping while threads live (it closes only moves made while the owner is paged in, and it hung the Pi once);
  - L1 set/way flushes, core-0 ARMop cleans and unmapping during the move.
- **Review:** a Fable kernel-source review found the mechanism. Two Opus reviews of the code followed, and their fixes are in: no early out, broadcast TLB invalidate, Nowhere = &1000, XN, the Safe re-clean, the task-exit clean, FIQs left on.
- **Workspace:** `MW_EXT` fields 48–75 (scratch page, counters). The worker code is unchanged.
- **Known:**
  - The ARMX6's SCU diagnostic bit (erratum 764369) reads 0 after b99's write. Held workers can't race the clean.
  - `*MWCInfo reset` doesn't clear the new counters.
  - 64K entries are skipped by the task-exit clean.

## 1.07 (build 107, 19 Dec 2026)
- **OS_ReadMonotonicTime is answered on the worker cores.** The worker reads the kernel's own MetroGnome word (`OS_ReadSysInfo 6`, item 77) instead of forwarding the call to core 0. That word is all the kernel's SWI reads.
  - A worker can never see a later time than core 0, because core 0's timer interrupt is what adds to the word. There is no anchor and no drift.
  - The address is accepted only if it is in kernel space and holds what the SWI returns. Kernel space means from 512 MB up, or in zero page when that is at 0. The ARMX6 ROM has zero page at 0 (item 77 = &10C), and every private table copies that page with megabyte 0. Otherwise the call is forwarded, as before. A same-build reload refreshes it in the reused workers.
  - `*MWCInfo` shows it per core ("monotonic time read here").
  - **ARMX6:**
    - MWCTest40 made 3.78 M worker SWIs in 30 s, with 1 forwarded (1.06: 2.7 M, all forwarded); PASS.
    - MWCTest46's threads ran 8.5x the sweeps of 1.06.
- **Narrowed page-move holds: in the code, off by default.** Set `MWC$PageHold` to `narrow` before loading to turn them on. Unset, every Service_PagesUnsafe holds every worker, exactly as 1.06 did.
  - **What "narrow" does:**
    - For the outermost move of up to 4 pages, it searches the private tables for the pages. Only the threads of a task whose table maps one are held (`TK_HOLD` bit 2).
    - Pages that are all in the kernel's free pool (by the CAM) hold no worker. Safe then skips the table walk and `bump_gen`.
    - It falls back to holding every worker for:
      - a page the kernel maps from 512 MB up;
      - any other page;
      - a section or 64K entry;
      - a worker on an unlisted table, a timed-out refresh or table drop, or a failed refresh (`MW_ORPHAN`);
      - an unchecked slot change (`TK_STALE`);
      - more than 4 pages, or a nested move;
      - a new table made mid-move.
  - **Why it is off:** the new MWCTest46 has 3 MWC threads rewriting and checking their own pages while core 0 moves them (a PMP claim by page number, then again from the free pool).
    - With narrowing on, 3 of 6 30-second runs found words wrong in the page just moved, right after the move. The bad words held stale data of the same thread, or another thread's data from the replacement page's previous use.
    - With narrowing off (the 1.06 hold), 6 of 6 runs were clean, up to 80,853 own-page and 80,853 free-pool moves and 1.78 M sweeps each.
    - The cause is not found yet. The kernel writes the replacement page through an uncached temporary mapping, so a stale cache line is the likely mechanism; the workers' timing differs between the two kinds of hold.
  - `*MWCInfo` shows the mode, the narrowed, skipped and made-whole counts, and why each move held every worker.
- **Review:** six independent agent passes, on the design before the code and on the code after. Their fixes are in:
  - the zero-page address check;
  - the orphan and stale-slot guards;
  - one wait for all held tasks;
  - the CAM free-pool test;
  - an `lr` clobber in `pmv_class`;
  - the counters reset with `*MWCInfo reset`;
  - parked parents excluded from the stale mark.
- **Layout:** `TK_SIZE` is now 68 (`TK_STALE`), and the workspace grew to 5632 bytes (`MW_EXT`).
- **ARMX6:** MWCTest44 PASS (640 M checks, 824,781 JIT blocks). MWCTest46 PASS ×3 with the default hold.

## 1.06 (build 106, 17 Dec 2026)
- **The clock cap is on by default on the i.MX6** (A9 build).
  - **How:** (The default is 948 MHz since the 1.18 beta.) At load, a callback runs `*MWCClockCap 852` quietly. The cap holds the CPU at 852 MHz, with all three regulators at 1175 mV, while any MWC thread is alive.
  - **`MWC$ClockCap`** set before loading overrides it: a speed (648–996), or `off` / `0` for no cap.
  - **On other chips** the command refuses quietly. The Pi build doesn't have it.
- **Why:** 0 A.D. ran 10 fights out of 10 clean with the cap (r38-1 to r38-10). That's 0 brownout flags in 520,401 ticks, at the same median 4.1 fps as at 1020 MHz. Without the cap, the ARMX6 board's supply sags under four cores plus the GPU at 1020 MHz, and programs crash within minutes.
- **ARMX6:**
  - loaded with the variable unset → 852;
  - `off` → no cap;
  - `900` → 900;
  - MWCTest40 PASS, one switch each way.

## 1.05 (build 105, 17 Dec 2026)
- **The version is now the build number.** Build 105 is version 1.05: `*Help MWC` and `*Modules` show "1.05 (17 Dec 2026)", `MWC$Version` is "1.05", and `MWC_Info` r0 is 105.
  - Every later build bumps it (build 106 = 1.06).
  - `build.sh` makes the strings from `BUILD` and the build date (`build/version.inc`), so they can't fall behind again.
  - `RMEnsure MWC 0.47` still passes.
  - The interface is unchanged: clients go by `MWC_Info` r8 (level 15), as before.
- Builds 47 to 104 all called themselves 0.47 (12 Dec 2026); their entries follow.

## 0.47 (work in progress)
- **`*MWCClockCap` holds while any MWC thread is alive** (build 105).
  - **Why:** 0 A.D. on 104 (r37) switched about 40 times a minute, as its pool went idle for over 1 s between bursts. Core 0's draw calls and the GPU then ran at 1020 MHz. One of two fights crashed, with about 100 brownout flags a minute; fixed 852 MHz had 0.
  - **Now:** a program using MWC threads stays capped until its last thread has ended, plus 1 s. Single-threaded programs keep the full speed.
  - **The cap also lowers the PU regulator (GPU/VPU)** to the cap's level, as the HAL does at that speed. 104 left it at 1250 mV. That's where the flags were (PU and SoC).
  - **ARMX6:** MWCTest40 PASS, with 1 switch each way for the whole run and PMU_REG_CORE &004C2613 (all three at 1175 mV) while capped.
- **`*MWCClockCap` tested; build 104's fixes.**
  - **ARMX6, build 103, cap at 852 MHz:**
    - the PLL read 852 MHz / 1175 mV while the workers ran and 1020 MHz / 1250 mV after;
    - switches took up to 198 us, with 0 lock failures and 0 brownout flags;
    - MWCTest40, 45, 44 (JIT and refetch) and 37 all passed;
    - `off` put Portable's 0/29 back.
  - **Build 104:**
    - threads waiting for core 0 to run a SWI count as work, so the cap no longer flaps during SWI-heavy runs: MWCTest40 now gives 1 switch each way instead of 22, and 2.7 M worker SWIs instead of 1.4 M;
    - MWC's clock hold stands aside while the cap is on;
    - enabling no longer fails when Portable happens to be at its slow setting (the clock source is checked after the hold).
- **`*MWCClockCap <MHz> | off`** (build 103, fixed in 104; i.MX6 A9 build only; tested on the ARMX6 17 Dec). It caps the CPU clock while MWC's workers have work, after 0 A.D.'s speed series (clean at 852 MHz and 660 MHz; faults at 948 and 1020, both without the cap; with it, 948 was clean on 21 Dec).
  - **Gate:** no worker starts a thread while the clock may be above the cap.
    - An idle worker that finds work asks core 0 for the cap (doorbell, or the ticker within 2 cs) and waits.
    - `pop` refuses under the scheduler lock until core 0 says it's capped.
  - **Down:** core 0 moves the cores onto the step clock, relocks the ARM PLL at the cap (DIV_SELECT = MHz / 12), moves them back, and then lowers the regulators to the HAL's level for that speed. That's Linux's order.
  - **Up:** after the workers have been idle with an empty queue for 1 s, core 0 stops them starting anything, makes sure no `pop` is in the middle, raises the regulators first (about 100 us), and then relocks at the old speed.
  - **Holding the clock:** while the cap mode is on, Portable's slow speed is held at its fast speed, so only MWC moves the clock. If something else moves it above the cap while capped, MWC puts the cap back.
  - **Safety:** a PLL that doesn't lock is set back, and the cap mode turns itself off (the workers then run as before).
  - **Off,** or MWC's exit, puts the clock, the regulators and Portable's indices back.
- **`*MWCVoltage [+<mV> | off]`** (build 102; i.MX6 A9 build only). A test aid for the ARMX6's faults.
  - **With no argument** it shows:
    - the CPU clock (PLL_ARM);
    - the ARM and SoC regulator targets the HAL has set (PMU_REG_CORE, 725 mV + 25 mV per step);
    - the regulators' brownout flags (MISC2), sampled every 2 cs from then on.
  - **`+25`, `+50` or `+75`** keeps both targets that much above whatever the HAL sets. It's put back within 2 cs after each HAL speed change, and never goes above 1300 mV.
  - **`off`** gives the HAL's value back.
  - **Safety checks:** it refuses on chips other than the i.MX6 Quad/DualLite (DIGPROG) and on regulators that are off or bypassed.
  - **ARMX6, loaded over 100:**
    - at 660 MHz the HAL's targets were 1175 mV;
    - `+25` gave 1200 mV, and it held through 100 s of MWCTest45 on all four cores (6.0 billion words, 0 wrong; 0 brownout flags in 6,285 ticks);
    - `off` put 1175 mV back.
- **ROOL's allocations are in** (build 101, native and RISC OS on Linux).
  - **SWI chunk &5B140** (prefix MWC; was the placeholder &5E700). **Error block &824400** (was &81A500); each error keeps its offset, e.g. "bad context block" is now &82441A.
  - **Reserved names:** module MWC, app Cores, commands MWCInfo, MWCKill, MWCProbe and MWCWatchdog. Still to ask for: MWCHist, MWCWatch, MWCDoorbell, MWCClockHold and Desktop_MWC.
  - **Compatibility:** programs that find MWC by name (`MWC_Info` with OS_SWINumberFromString, then MWC_Info's r7, as UnixLib does, or `SYS "MWC_..."` in BASIC) work unchanged. Anything that hard-coded &5E7xx or tested for &81A5xx errors must be rebuilt. In this repository, that was only two RISC OS on Linux tests (`rol/test/fres.c`, `exitt.c`), now updated.
  - The native code is unchanged apart from the two numbers. The A9 build was built and checked for the new header word and error numbers.
- **`*MWCClockHold [on|off]` and a log of MWC's CPU speed changes** (build 100).
  - **Off:** MWC no longer holds the ARMX6's 'slow' speed at 'fast' while its workers have work (Portable_Speed2 8). It puts the user's 'slow' back at once and leaves the speeds alone after. On is the default.
  - **The log:** each speed change MWC makes is recorded with MWC's tick and the MHz reported after it, 16 kept. The `*MWCHist` header shows the count and the newest 4, so after a fault they can be compared with the freeze's tick. The log goes on while the history is frozen.
  - **Why:** 0 A.D.'s ARMX6 faults are single-bit errors in intact instructions. On the ARMX6 the CPU's PLL was found at 1020 MHz (PLL_ARM DIV_SELECT 85), above the table's 1008 MHz and the i.MX6Q's 996 MHz rating, with VDD_ARM's target at 1225 mV. CCM_CCR read &0 (reset value &040116FF), and Portable_Speed2 reported index 187 (of 0–29) and 1248 MHz. Clock margin is now the lead.
  - **ARMX6, build 100 loaded over 99:** MWCTest40 passes (39.4 million counter reads, 0 wrong); its two speed changes were logged.
- **`*MWCHist freeze` you can check, and the SCU erratum bit** (build 99).
  - **Freeze:** it already latched until `*MWCHist on` (or a reload); nothing else turns recording back on, and a program's exit doesn't. Build 99 makes that checkable: a freeze records MWC's tick, and the header shows `(frozen at tick N)` with counts of freezes asked for and `*MWCHist` commands seen. It also sets **`MWC$HistFrozen`** to that tick (`0` after `*MWCHist on`), so a fault handler can read back that its freeze arrived. On the ARMX6 a freeze from a user-mode BASIC task with `XOS_CLI "MWCHist freeze { > null: }"` held after the task had ended.
  - **Erratum 764369 (i.MX6 ERR004325):** MWC writes bit 0 of the SCU's diagnostic register (PERIPHBASE+&30) on core 0 at load, as Linux does. On the ARMX6 that register reads 0 before and after (also when written from BASIC), so it may be write-only or ignored there; `*MWCInfo` shows the before and after. MWC's cache maintenance by address (`MWC_CacheOp`) now starts with a `DSB ISH`, the erratum's other half.
  - **On a reload over running cores,** core 0's errata bits and the SCU bit are now applied again (before, the `*MWCInfo` line showed 0s).
  - **ARMX6, build 99 loaded over 98:** MWCTest37 passes; MWCTest39: 1.3 million first touches, 0 wrong; MWCTest40: 46.8 million counter reads, 0 wrong.
- **The interrupt history without vector claims** (build 98; replaces build 97's).
  - **What went wrong in 97:** build 97 put veneers on core 0's IRQ, data abort, prefetch abort and undefined-instruction vectors with OS_ClaimProcessorVector. The kernel lets a claimant release a vector only while it's still the current one. A module that claims and releases those vectors itself can't release under a later claimant, so on the ARMX6 the abort chain behind MWC broke: 0 A.D. died committing a stack page ("ARMEABISupport could not handle an abort"), and the Filer went wrong. Build 97's own release code also passed its two registers the wrong way round. My checks of 97 took no aborts that needed the handlers behind the veneers.
  - **How 98 records:** it claims no processor vector. MWC's own interrupt hooks record: the centisecond ticker (TickerV, in every timer interrupt) and MWC's doorbell interrupt. Each takes where core 0 will return to, from the kernel's frame at the top of the IRQ stack, plus the mode it came from and MWC's tick. They go into the same 4,096-entry ring, with the same `*MWCHist` commands. It no longer sees other devices' interrupts or aborts.
  - **ARMX6, freshly restarted, build 98:**
    - MWCTest39 (1.7 million first-touch aborts on core 0, the case 97 broke) passes, 0 wrong;
    - MWCTest37 passes;
    - MWCTest40: 63.2 million counter reads, 0 wrong.
- **Core 0's exception history, `*MWCHist`** (build 97). It's for 0 A.D.'s ARMX6 crashes, where one instruction executed as if bit 19 of its encoding were set while the code in memory was intact.
  - **How it works:** a small veneer, in an RMA block, sits on each of core 0's IRQ, data abort, prefetch abort and undefined instruction vectors (OS_ClaimProcessorVector). Each records where core 0 will return to, the mode it came from and MWC's 2 cs tick in a 4,096-entry ring, then goes on to the handler before it. It keeps every register and the flags. The vectors are released at MWC's exit; if another claimant came after, the block is kept, frozen.
  - **Commands:**
    - `*MWCHist [<n>]` shows the newest entries;
    - `*MWCHist freeze` stops recording, for a program's fault handler to keep the moments before a fault;
    - `*MWCHist on` records again;
    - `*MWCHist find <address>` lists entries within 16 bytes of an address.
  - **ARMX6:**
    - MWCTest37 passes;
    - MWCTest40: 59.4 million counter reads, 0 wrong. Each read's trap is recorded too, which costs about 7% there.
    - Idle, the desktop takes about 400 IRQs a second, almost all returning to the kernel's idle WFI.
- **`*MWCWatch`, to catch writes into code** (build 96), and **MWCTest41**.

  **Why.** riscos-mesa's decodes of 0 A.D.'s ARMX6 crashes, checked against libMesaGPU's code, show single-bit changes in how two instructions behaved:
  - in five M5bs, `rsbs r2, r2, #31` (E272201F) in libgcc's `__umodsi3` acted as if its Rn were r10 (bit 19);
  - in M8, a `bls` (9A000011) acted as `bhi` (bit 28).

  **MWCTest41** asked whether core 0 simply computes wrongly under load. Core 0, single-tasking with no SWIs, calls the same `__umodsi3`/`__udivsi3` on a table of 4,096 inputs and checks every result, while MWC threads burn power: NEON multiply-accumulate, and 8 MB memset/memcpy streams like Mesa's uploads. On the ARMX6, 60 s each: 917 million calls with no threads, 562 million with 3 burning (core 0 slowed by memory contention), 0 wrong both times.

  **What `*MWCWatch` does.** `*MWCWatch <address> <length>` (hex) keeps a checksum of each 4 KB page in a region and checks 16 pages every 2 cs from MWC's ticker (pages not mapped are skipped, through ATS). A page that changes is counted with its address and time, and the first 4 are copied as they are now. `*MWCWatch save <file>` writes the header and those 4 pages, to compare with the library file. `*MWCWatch off` stops, and `*MWCWatch` alone shows the counts.

  **Tested on the ARMX6:** the ROM (4 MB, 11 sweeps) shows 0 changes. MWC's worker block (128 KB) shows 1,143 changes, with 4 pages captured and saved (16,448 bytes).

  **Known gap:** on a reload over cores started by an earlier load, the errata line shows 0s, because the cores aren't started again. The bits set by build 95 stay.
- **The Cortex-A9 errata workarounds on every core** (build 95, ARMX6). The i.MX6's Cortex-A9 (r2p10) has published errata that Linux works around on every core as it starts, by setting bits in the core's diagnostic register:
  - 743622, bit 6: "a faulty optimisation in the Cortex-A9 Store Buffer may lead to data corruption";
  - 751472, bit 11;
  - 761320, bit 21: full cache-line writes from two cores can deadlock the SCU;
  - 794072, bit 4;
  - 845369, bit 22.

  On the ARMX6, core 0's diagnostic register read &00400800: the boot loader had set only 751472 and 845369. Cores 1–3 came up the same.

  Build 95 sets all five when MWC starts the cores. It does core 0 at load, with IRQs off, and each worker in stage 1, but only on an r2 Cortex-A9. `*MWCInfo` shows each core's register before and after: &00400800 → &00600850 on all four. Changing core 0 changes it for all of RISC OS until the next restart. That's what Linux does, and the owner agreed.

  This is aimed at 0 A.D.'s ARMX6-only crashes: a register or the flags changed between two instructions (data that a store buffer fault could explain), and a hard lock-up after one (what the SCU deadlock looks like). Neither is proven yet.

  ARMX6, freshly restarted, build 95:
  - MWCTest37 passes;
  - MWCTest40: 63.8 million counter reads, 0 wrong (64.2 million without the bits);
  - MWCTest36 (30 s): 0 wrong, 24 frames a second.
- **`*MWCDoorbell off`, a test switch** (build 94; for 0 A.D.'s crash, which is clean on the Pi 4 with the same MWC and happens only on the ARMX6). It stops the worker cores ringing core 0's doorbell. Their SWIs for core 0 are then served from MWC's callback on the centisecond ticker (TickerV) and at core 0's next SWI exits, so the doorbell interrupt (SGI 0 through the i.MX6 HAL and GIC) is never taken on core 0. `*MWCDoorbell on` (the default) puts it back. Build 93 tried disabling the doorbell's interrupt with HAL_IRQDisable instead, but the GIC can't disable an SGI, and core 0 still took 60,000 doorbells. So build 94's workers check a flag in the scheduler block before ringing core 0 (worker-to-worker doorbells are unchanged). ARMX6: MWCTest37 with doorbells off passes, and `*MWCInfo` shows 0 doorbells to core 0.
- **Fixes from a peer-checked review of the A9 code, and MWCTest40** (build 92). Four reviewers each read one area (core 0's counter emulation, core 0's interrupt and callback paths, serving, the worker cores), and a second reviewer checked each report against the code, the kernel source and the architecture. None found a way for MWC to change a user register on core 0. Fixed:
  - the build-90 frame guard no longer copies or puts back the frame when MWC's callback runs inside one of its own serves (a served SWI that runs callbacks, such as OS_ReadC): it could have put the inner frame's words over the outer one;
  - `a9_l2op` (A9) reads the PAR with IRQs off, as `cacheop` does: an interrupt handler's own address translation could have replaced it;
  - `a9_l2op` does nothing for `MWC_CacheOp` op 3 (to the point of unification), which it had turned into an outer-cache invalidate.

  Forwarded SWIs that act on the program core 0 is running rather than on the thread that asked (OS_Control, OS_Exit, OS_SetEnv, OS_CallBack, OS_SetCallBack, OS_ChangeEnvironment, OS_ExitAndDie, OS_LeaveOS) are counted, with the last one, in `*MWCInfo`. They are not refused yet.

  **MWCTest40** (asked for by 0AD): core 0, single-tasking as 0 A.D. runs, reads the counter with MRRC (on the ARMX6 an undefined-instruction trap emulated by MWC) and does a VFP add every round, checking r2–r11, the flags and d0, while 3 MWC threads make forwarded SWIs and VFP work. ARMX6, build 92, 40 s: 64.2 million counter reads, 0 wrong; the threads' SWIs 4.3 million. MWCTest37 passes on the ARMX6 and on the Pi 4 with build 92.
- **0 A.D.'s registers compared between MWC's doorbell interrupt and MWC's callback** (build 91; from riscos-mesa's decode of 0 A.D.'s r21 crash, where r2 took r10's value between two register-only instructions with the main thread alone on core 0, so on an interrupt's way into or out of its code). When MWC's doorbell interrupt finds core 0 in user mode with a thread waiting for it, it keeps the program's r0–r3, r11, r12, pc and PSR from the kernel's frame at the top of the IRQ stack (and r4–r10 as the interrupt handler sees them). When MWC's callback then runs on that interrupt's way out (the same pc and PSR), it compares them with what the kernel holds for the program by then: r0–r6 and r10–r12 in the kernel's frames above the callback, r7–r9 in registers. That covers the stretch from the interrupt to the callback (the kernel's IRQ exit and callback entry, other IRQ handlers, other transient callbacks before MWC's) that build 90's frame guard can't see. `*MWCInfo` shows "interrupt-to-callback check (b91): compared N, different M", the last difference and counts by register. The registers taken from the kernel's frame (r0–r3, r11, r12) are exact. r4–r10 are taken from live registers in the interrupt handler, and differ now and then (about 1 in 2,700 on the ARMX6, all seven together), which means the dispatcher had them in use: they are reported but don't count against anything. ARMX6: MWCTest36 (30 s, 3 pool threads, file reads): 71,990 compared, r0–r3, r11, r12 never different, 0 wrong. **MWCTest39** (new, asked for by 0AD): core 0 first-touches pages of 32 MB mmap areas (STR, STRD, STM and VST1 into fresh pages, each an abort that the abort handling maps and completes) while holding r1–r11 and the flags; 3 MWC threads mmap, first-touch and munmap areas of their own and start threads. ARMX6, 40 s: 2.1 million first touches on core 0 (0.7 µs each), 0 registers or flags wrong, 0 pages with wrong data; workers 387,392 pages, 301 threads, 0 wrong. MWCTest37 passes on build 91.
- **A guard on the kernel's callback frame, and a failed load undone cleanly** (build 90; for 0 A.D.'s crash, which happens only with its pool on MWC's workers). MWC's transient callback serves the workers' SWIs on core 0 with interrupts on. Above its frame on the SVC stack sit the kernel's `process_callbacks` frame and the interrupted program's registers: r0–r6, and the PSR in the r12 slot. Those are reloaded into the program when the callback returns. A stray write there by something MWC serves would change a register or the flags between two instructions, as in 0 A.D.'s M5b (r2 became r10) and M8 (the flags changed between `cmp` and `bls`). Now the callback copies those 15 words before serving and compares them after. A change is counted, with the word, the old and new values and the last SWI served, and the word is put back. `*MWCInfo` shows "callback frame guard (b90): checked N, changed M", plus the PSR word last seen. Build 90's first load on the ARMX6 (over build 89) failed with "a worker core didn't start". Before this build, that left the old block's move request and hold in place, so a later load of build 89 reused a block whose idle cores all left for the abandoned one, and no thread ran until a restart. Now a move that times out is taken back. If no core had moved, the old block works as before and the new one is freed. If some had, the old block is marked unusable, so a later load says "restart the machine" instead of hanging. ARMX6, freshly restarted: build 90 loads; MWCTest37 passes; MWCTest36 (3 pool threads, 8×4 KB file reads a job, 30 s) has 0 wrong with 92,431 callbacks checked and 0 frame words changed (the frame's PSR word was user mode, as expected); build 89 then 90 loaded over it both move the cores, and MWCTest37 passes after each.
- **SPSR_svc kept across MWC's interrupt-time SWIs** (build 89; from riscos-mesa's decode of 0 A.D.'s M8, where the condition flags changed between a `cmp` and a `bls`). MWC's doorbell interrupt (and its 2 cs ticker) call OS_AddCallBack in SVC mode, which overwrites SPSR_svc as well as lr_svc. The kernel's Docs/32bit says code that uses SPSR_svc must keep interrupts off for that reason, so this only matters for code that doesn't. MWC now saves and restores SPSR_svc around those SWIs anyway. MWCTest38 (SVC code with IRQs on sets SPSR_svc, spins 16 instructions, reads it back) shows that SPSR_svc changes that way about 6 times per million rounds on the ARMX6 from the system's other interrupt code, with or without MWC's threads, and with build 88 or 89 alike. So MWC doesn't add measurably to it, and it isn't M8's cause. MWCTest36 now also checks core 0's condition flags (N, Z, C, V set to known patterns, 48 instructions that don't touch them, read back): ARMX6, main thread alone on core 0 as in 0 A.D., 3 pool threads, 140 s: 469 million flag checks and 1.9 billion register checks, 0 wrong.
- **A task's threads outlive its Wimp_CloseDown, as on one core** (build 88, both builds; from UnixLib's P125 hang). MWC ended a Wimp task's threads at Service_WimpCloseDown. A program that calls Wimp_CloseDown and goes on running (to join its threads, or to finish as a plain program) lost them mid-SWI. In UnixLib's `regcheckwimp` one of them held UnixLib's big lock, and core 0 waited for it for ever (Alt+Break; UnixLib rc9 now takes a dead owner's lock over). Now, when the task itself calls Wimp_CloseDown and MWC's exit handler is still the current one, its threads are kept and end at OS_Exit (MWC's exit handler calls MWC_TaskExit). If the handler has been replaced, they end at Wimp_CloseDown as before. `*MWCInfo` counts "kept past Wimp_CloseDown till exit". RISC OS on Linux gets the same, with an exit handler of its own (it had none; a program's threads ended only at Wimp_CloseDown or MWC_TaskExit). MWCTest37 (a Wimp task starts 3 threads making forwarded SWIs, calls Wimp_CloseDown after ~300 calls, then waits for them): build 87 ends them, build 88 lets all 3 finish 100,000 calls on the ARMX6 (1.9 s) and on the ROL Pi 4 (8.2 s); QEMU too. MWCTest36 passes on both after it (ARMX6 60 s, ROL Pi 30 s).
- **!Cores works on RISC OS on Linux** (ROL MWC 0.47, and !Cores). The ROL module left the per-core part of `MWC_ReadStats`, threads' cores and times, and `MWC_ReadCore0` empty, so !Cores showed every core idle. It now reads them from Linux: each worker CPU's busy time from `/proc/stat` (whole-CPU, so Linux work on it counts too), the MWC thread running on each, every thread's last core and CPU time from `/proc/<helper>/task/<tid>/stat`, and core 0's idle time (no per-task split on core 0 yet). !Cores also falls back to `OS_ReadMemMapInfo` for the amount of RAM when `OS_Memory 8` gives nothing, as on ROL. On the ROL Pi 4 with MWCTest31 running: loads per core, "t31 33%" on core 1, all six threads with their cores and times, and the memory bar (1.6 GB).
- **The RISC OS on Linux build brought level with native** (ROL MWC 0.47, interface level 15). It had last been updated at build 54. `MWC_ReadCounter` returns the counter's rate in r2, on core 0 and in the helper. `*MWCInfo` says 0.47, shows the last thread fault with every register (as native build 86), and `*MWCInfo reset` clears the forward timings. The rest of native's 0.47 work doesn't apply to ROL: it has no serving budget to pause or lift (builds 73, 77, 81), already checks file handles only for other tasks' file SWIs (82), shares slots through a memfd rather than private page tables (84, 85, 87), and Linux sets the cores' speed (78–83). Under QEMU: MWCTest21a, 29, 30 and 31 pass (results/rol-0.47-qemu-15dec.txt); MWCTest19a's thread starts take about 2 ms under QEMU's emulation. On the ROL Pi 4 (results/rol-0.47-pi4-15dec.txt): MWCTest21a, 19a (thread starts 0.65 ms average), 29, 30 and 31 (1.2 million rounds, 0 bad) pass, and filet2 does 74,811 reads in 10 s with 299,256 forwarded SWIs served (30 us round trip). MWCTest29 no longer calls OS_AMBControl on ROL, where even XOS_AMBControl ends RISC OS ("Bad AMBControl_SWI", then power off).
- **Page moves patched for pages the OS shows at 'Nowhere'** (build 87, both builds; from riscos-ffmpeg's two Reel thread faults on b85/b86). When the OS moves pages (Service_PagesUnsafe/Safe), MWC skips patching threaded tasks' private tables for pages whose logical address is above 512 MB and outside its own table blocks (the 0.44 fast path), because no private table can hold them. Only -1 counted as "not mapped". But the kernel gives every page that isn't mapped now the address 'Nowhere' (a kernel address whose L2PT entry is always 0). With lazy task swapping on (b84), that includes pages of the task paged in that haven't been touched since its last switch. So when the VPU's contiguous claim at Reel's start moved such a page of Reel's code, the patch was skipped, and a worker ran on from the old physical page, now the VPU's. That fits both faults: the registers were still the thread's entry state, the pc 11 instructions on, after zero words (ANDEQ, no effect), and a load at an odd address. Now a page whose logical address isn't really mapped (empty L1 or L2 entry) takes the full patch, and `*MWCInfo` counts it as "not mapped". ARMX6: MWCTest29, MWCTest31 (1.2 million rounds), filet2 (11,091) pass.
- **A thread fault records every register** (build 86, both builds; asked for by riscos-ffmpeg after one worker-thread fault in 12 Reel cycles on b85, which looked like a corrupt fp). `*MWCInfo` now prints the last thread fault's r0-r12, sp, lr, pc and cpsr as saved at the fault, after the fault log. MWCTest30 (a thread sets r0-r11 to &A0-&AB, then faults) shows them all on the Pi.
- **Build 84's lock-ups fixed** (build 85, both builds; from riscos-ffmpeg: Reel locked the ARMX6 4 times in about 10 starts with b84, never with b83). MWC tells which task is paged in (`cur_id`) by the physical page mapped at &8000, read from the OS's page table. With lazy task swapping on (since b84), that entry is empty after every task switch until the program touches &8000 again, and a C program like Reel rarely does. So MWC saw "no task", the callback that runs threads' forwarded SWIs ran none of them, and Reel's main thread waited in `MWC_Core0Wait` forever without returning to Wimp_Poll. BASIC tests didn't show it: BASIC's workspace is at &8000. Now `cur_idt`, used on the paths a program's SWIs and MWC's callbacks take (thread creation, serving, MWC_Core0Wait, MWC_Kill, park/resume/exit/refresh), touches &8000 first if it isn't mapped, so the OS maps it. Service handlers keep the plain read: a first try that also touched it there crashed a Pi at a program's exit (a page mapped while the slot was being replaced outlived it). Service_NewApplication falls back to the Wimp task handle when &8000 isn't mapped. A slot change seen in Service_MemoryMoved is checked again at the next serve. `capture` no longer turns lazy swapping off and on: it touches each page of the slot, which maps them in and leaves them mapped (first thread of a 4 MB task: 0.5 ms, was 11 ms). `*MWCInfo` counts "&8000 mapped in for the task check". ARMX6: filet2 (UnixLib, in a TaskWindow) twice in a row, 10,667 and 10,424 reads (b83: 7,328), &8000 mapped 414 times, no faults; MWCTest19a/20/21a/22a/29 pass; core 0 loses ~1% with a 32 MB slot (MWCTest28e). Pi: filet2 twice (12,361 and 12,387), MWCTest19.
- **Lazy task swapping is left on** (build 84, both builds; from riscos-ffmpeg: Reel 2–3 times slower on the ARMX6 with MWC loaded, even with no forwarded SWIs). MWC used to turn the OS's lazy task swapping off at load, so that a worker never met a page of a threaded task's slot that wasn't mapped yet. With it off, every Wimp task switch on the desktop maps whole slots out and in. On the ARMX6 that took a quarter of core 0 for an 8 MB task and half of it for a 32 MB one (MWCTest28e: a user-mode loop reading the cycle counter back to back; the same ~130 interruptions in 0.65 s, totalling 25% of the time against 1% without MWC, single stalls up to 112 ms). A register loop ran 1.37 cycles a pass instead of 1.01, and a 200 MB copy at 138 MB/s instead of 170 (MWCTest28/28c). On the Pi it cost about 2% (32 MB). Now MWC only reads the setting, and `capture` (a threaded task's private table) turns it off just while it copies the table, which maps the current slot in whole, then on again. Physical pages don't move on a task switch, and page moves are still patched (Service_PagesSafe). Cost: the first thread of a task, or a slot change, maps the slot in once (11 ms for the first thread of a 4 MB BASIC task on the ARMX6). With build 84 on the ARMX6 (32 MB slot): 1% lost, loop 1.01 cycles a pass, copy 170 MB/s, the same as without MWC. MWCTest29 (a worker thread reading and writing every page of a 24 MB block after its task was swapped out and in, three rounds) passes on both machines with lazy swapping on. ARMX6: MWCTest19a/20/21a/22a pass; Pi: T14/16/19/20/21 and MWCTest19b pass.
- **The clock hold shares with other holders** (build 83, from riscos-ffmpeg: Reel now holds 'slow' at 'fast' while playing too). If 'slow' is already 'fast' when MWC's hold starts, MWC sets nothing and puts nothing back. When the hold ends, it puts the user's 'slow' back only if 'slow' is still 'fast': if someone changed it since, it's theirs. Before, the two holders could leave 'slow' at 'fast' for good. The ARMX6 was found that way (index 29) after a Reel run and was put back to index 0 (324 MHz). MWCTest26 (another holder; 'slow' changed while MWC holds it): build 83 passes on the ARMX6, build 82 fails. On the Pi, whose 'slow' and 'fast' are its only two speeds, the 'changed' case can't be told apart and is skipped. T19 passes on the Pi.
- **From a second outside review, on performance** (build 82):
  - **File handles are checked only when needed.** Every serve used to clear the record of which handles are on a local disc and make XOS_Args 254 for each handle asked about. That record only matters for another task's file SWIs (served in any task's turn, 0.46). Now a serve checks handles only for 64 serves after such a SWI asked; otherwise it just clears the record. MWCTest25 (a thread reading a local file while its own task waits): build 81 and 82 alike.
  - The scheduler lock's barriers are `dmb ish` / `dsb ish` (normal memory, these cores), and `a9_rdcnt` loads its block's address once, not on every seqlock retry.
  - filet2 (UnixLib rc6) single-tasking on the ARMX6, alternating: build 81 12,104 and 11,672; build 82 12,528 and 12,037. T14/16/19/20/21 pass on the Pi (filet2 13,092); MWCTest19/20/21/22a on the ARMX6.
  - Not taken:
    - ASIDs: RISC OS's mappings are global, so they'd need MWC's private tables rewritten as non-global. Task switches on a worker and TLB-wide flushes are rare in the workloads measured.
    - A lock-free FutexWake when nobody waits: UnixLib only wakes when its futex word says someone does.
    - One-core doorbells on the Pi: thread starts there already take 0–3 µs.
    - Unrolling the L2 loop: by-PA operations on the L2C-310 r3p2 each wait for the line, so the loop overhead doesn't count.
- **"Only waiting for its threads" is recognised more often** (build 81). Build 77 lifted the 40% limit only for a serve within 1 ms of MWC_Core0Wait returning; now it's within 10 ms of the task's last MWC_Core0Wait (stamped on entry and on return), and only while the task paged in is the one that waited. With UnixLib rc6 (one OS_GBPB per lseek + read) filet2 on the ARMX6: single-tasking 9,594 → 12,312 reads in 10 s (no pauses, average wait 5 µs; core 0's 0.78 ms per read is now the limit); in a TaskWindow 6,086 → 7,210 (the rest is the TaskWindow switching to the desktop; the desktop kept redrawing). Pi: T14/16/19/20/21 pass, filet2 14,077. ARMX6: MWCTest19/20/21/22a pass.
- **Fixes from an outside review** (build 80):
  - `MWC_ReadStats` word 0 is the interface level, 15, as `MWC_Info` r8; it said 4 since level 4. !Cores and other readers only test it as "at least".
  - **A9: a conditional MRRC (CNTVCT) is tested against the caller's flags** in both counter-read handlers (core 0's and the workers'). An implementation may trap a conditional UNDEFINED instruction whose condition fails; MWC used to emulate it anyway, writing Rt/Rt2. Now a failing one does nothing, and cond &F isn't taken as an MRRC. QEMU test `test/a9-cntvct-emu-qemu-test.s` gains the cases (MRRCEQ passing, MRRCNE failing, and the handler entered for a failing MRRCEQ); build 79's handler fails the last.
  - `*MWCInfo reset` also clears "serves with no limit" and the clock-hold count.
  - Reviewed and left: the TickerV/serve_body window race only makes the accounting slightly conservative; `dsb` is already full-system; a page move that outlasts the 125 ms worker wait is counted (it can't be stopped).
- **The clock hold also counts threads waiting for core 0** (build 79): a thread whose SWI core 0 has yet to run, or is running, counts as work, so an I/O-bound program keeps the fast clock while core 0 serves it. MWCTest24 (a thread making SWIs core 0 runs, for 3 s) shows the other limit: while the program's own task waits outside MWC (INKEY in a TaskWindow), its threads' SWIs wait for that task's next turn (one waited 3.99 s). UnixLib's pthread waits use MWC_Core0Wait and aren't affected; a Wimp program should give MWC a forward word (MWC_SetForwardWord) as its Wimp_Poll poll word. filet2: ARMX6 6,402, Pi 12,468; MWCTest19 passes on both.
- **The CPU clock is held up while workers have work** (build 78, both builds, where Portable_Speed2 is there). Once the desktop has idled a couple of seconds, the ARMX6 drops the whole chip to its 'slow' speed (324 MHz against 1,008): whatever switches it sees core 0 idling, not the workers, so MWC threads ran 3 times slower whenever their program's main task sat in Wimp_Poll (MWCTest23b: a 0.2 s worker job took 0.6 s). MWC_Core0Wait doesn't cause it. While a worker is busy or has queued work, MWC now sets 'slow' to the 'fast' speed (Portable_Speed2 8, in a callback from core 0's 2 cs ticker), and puts the user's 'slow' back 1 s after the workers have none, and at RMKill. `*MWCInfo` shows "CPU clock: 'slow' held at 'fast' ... N times". ARMX6: the same job after idling takes 0.20 s. Pi: 0.23 s against 0.22 s busy. T14/16/19/20/21 and filet2 pass on the Pi.
- **No 40% limit while core 0's task only waits for its threads** (build 77, both builds). A serve that comes straight from `MWC_Core0Wait` (within 1 ms of it returning) isn't paused at the limit: the task on core 0 is blocked waiting for those very threads, so pausing only slowed it down. `*MWCInfo` counts these serves. filet2 on the ARMX6: 2,898 → 6,742 reads in 10 s, pauses 559 → 82; the desktop kept redrawing during the run (core 0 63% busy). On the Pi (12,896) few serves come that way, so little changes there. T14/16/19/20/21 pass on the Pi.
- **ARMX6: idle workers now wake at once for new work** (builds 74–76). Build 74 adds, for each worker in `*MWCInfo`, how long threads waited in the queue while a worker was idle ("starts with a worker idle N, average, longest"), and on the A9 its doorbell count. They showed that the doorbells b65 sent itself (a GICD_SGIR write) never arrived on the ARMX6: 0 taken, so new work waited for the worker's next 1 ms tick (133–626 µs on average, up to 765 µs). Build 75 rings them through the HAL's doorbell device (HALDevice_DBellRing, cores as a bit mask), as core 0's doorbell always was: threads start 1–3 µs after they're queued, before MWC_ThreadCreate returns (the Pi's figure). Build 76 rings one core, not every sleeping one: the thread's own core if it sleeps (the queue leaves a thread for its own idle core), else the first that sleeps. MWCTest19/20/21/22a, filet2 (2,898 reads) on the ARMX6; T14/16/19/20/21 and filet2 (12,429) on the Pi.
- **Threads rarely change core** (measured with Reel playing on the ARMX6, `tests/a9/thmv.bas`): 7 moves in 959 slices over 5 s. The queue already keeps a thread for its own core while that core is idle.
- **Paused serving resumes at the next tick** (build 73, both builds). Core 0 serves forwarded SWIs for at most 40% of each 10 ms. When it hit that limit, it resumed with `OS_CallAfter 1`, which the kernel runs after two ticks ("n+1" compensation), so 10–20 ms later, plus the wait for the callback: 20–28 ms cycles. MWC now claims TickerV and resumes at the first tick once three quarters of the window has passed. filet2 on the ARMX6 (a 4 KB read takes core 0 0.78 ms there): 1,596 → 2,783 reads in 10 s; waits over 10 ms 351 → 97. Not yet run on the Pi. The ROL build still uses OS_CallAfter.
- **A Cortex-A9 build (builds 61–64; runs on the ARMX6, see results/a9-first-run-armx6-14dec.txt).** The same source builds a second binary with `--defsym PLAT_A9=1` (see `build.sh`): same module name, SWIs, version and interface, for i.MX6 machines such as the ARMX6. A9 differences:
  - the A9 has no generic timer, and the ARMX6's CPU clock changes as it runs (the A9's global and private timers run at half of it). So the counter is the i.MX6's EPIT2: HAL timer 2, found stopped, on ipg_clk, which doesn't follow the CPU clock. It's a 32-bit down-counter made 64-bit by core 0's 2 cs ticker. Its rate is measured against the centisecond clock at load;
  - each worker's 1 ms slice is its private timer (PPI 29; the i.MX6 HAL numbers core n's own interrupts 128 + 32n + ID). Its rate is measured at load, so a slice is longer while the CPU runs slower;
  - the A9 has no hardware divide: a software divide, with the divisions by the timer rate worked out once at load;
  - idle workers: on the ARMX6 WFE and WFI both come back early with nothing pending, so after 64 empty WFE wakes a worker sleeps in WFI and looks again only after its 1 ms tick (new work waits up to 1 ms then);
  - a worker core's L1 data cache is invalidated, and ACTLR's SMP and FW bits set, before its caches go on;
  - user mode can't read the counter: `MWC_Info` r2 is 0, so libraries that read it themselves stay off MWC until they ask `MWC_ReadCounter` instead;
  - the routines were checked on QEMU's i.MX6 (sabrelite) model: 220 register combinations of the divide, the counter, the private timer, and the stage-1 cache code.
- **Divisions by the timer rate are worked out once** (both builds), instead of a divide on every forwarded SWI, page move and tick.
- **Interface level 15:** `MWC_ReadCounter` also returns the counter's rate in r2, and is answered on a worker without core 0. `MWC_Info` r2 = 0 means user mode can't read the counter (the A9 build).
- **A worker's tick lets the thread run on** when nothing else could run on that core: the run queue is empty, and there is no hold, deadline, reload or table change. Before, every 1 ms tick saved the thread and put it back on the queue, where an idle core could take it. So a lone busy thread could move between cores every tick, with cold caches, TLB and branch predictor each time. GearDox's dynarec ran 1.3–1.6× slower on a worker than on core 0. `*MWCInfo` shows "ticks N (M ran on)" for each core. (build 55)
- **MWC's own Wimp task** (build 56) is **held back** (switched off from build 57). Build 56 placed its code in front of the Service_WimpCloseDown handler, whose `9b` jumps then landed on the new code's own exit. That popped the wrong registers in the OS whenever a desktop task started or ended, which hung the Pi at boot and when any module task started. Fixed in build 58. Build 59 (task on) ran, but on the file test it gave no gain and added task switches (longest wait 24 ms -> 203 ms), so it stays off.
- **Wimp_Poll and Wimp_PollIdle from a worker thread are refused** with "MWC: Wimp_Poll can't be called from a worker thread (poll from a core-0 thread)" (error &81A51B), instead of being forwarded. Served in a callback on core 0 they switched tasks there, and the program stalled silently (OpenJDK's AWT thread, 12 Dec). Native and ROL.
- **System variables while loaded:** `MWC$Version`, `MWC$Level` and `MWC$Cores` (worker cores + 1), so !Run files, launchers and BASIC can see MWC without a SWI. Native and ROL.
- **`*MWCInfo reset`** clears the whole "waits for core 0" line: counts, times, the longest wait, its SWI and its caller.
- **Fixes from the 0.46c audit (0.47a):**
  - page moves patch private tables even when the RMA has no room for the lookup table;
  - a table refresh keeps the old table, rather than freeing it, if a worker is still on it after 125 ms;
  - page-move timeouts are counted;
  - the file-handle check skips empty words;
  - filing-system names match in either case (native and ROL).
- **Version:** 47.

## 0.46c
OS_PlatformFeatures 34 (read CPU features) is served in any task's turn. Native and ROL.

## 0.46b
`*MWCInfo`'s SWI table gives each SWI's longest wait and its caller (pc, lr).

## 0.46a
`*MWCInfo` names the caller of the forwarded SWI that waited longest.

## 0.46
File SWIs are served in any task's turn again, but only on handles that FileSwitch says are on a local disc (checked at each serve):
- OS_GBPB 1–4;
- OS_BGet and OS_BPut;
- OS_Args 0–3, 5 and 6.

OS_PlatformFeatures 0 is served too. Native and ROL.

## 0.45f
Fixes from UnixLib's reviews:
- core 0 takes the scheduler lock from a holder stuck for 125 ms, and `*MWCInfo` says who held it and where;
- FIQs are masked in the worker vectors and while idle;
- TLBs are invalidated on every core after served page-table SWIs;
- a fault resume is sanitised.

## 0.45 — interface level 14
- **Faults on a worker are handed to the faulting thread's own handler:** `MWC_SetFaultEntry` (a fault block on its stack), then `MWC_ResumeContext` to carry on. Java's null checks and stack banging use it.
- **On the Pi 4:** 40,000 faults handled, about 2.5 µs each.

## 0.44a
- A task's exit kills only its own threads.
- Level-13 serving no longer takes file SWIs.
- Dynamic-area SWIs are narrowed to areas 256 and up, and OS_DynamicArea 21/22.

## 0.44 — interface level 13
- **Forwarded SWIs that need no Wimp context are served in any task's turn,** not only in the calling task's.
- **OS_Word 14** is served in any turn.
- **Page moves outside application space** skip the private-table scan.
- **First release of the RISC OS on Linux build** (`rol/`):
  - a helper process per task;
  - SWIs forwarded to core 0;
  - futexes;
  - suspend, kill and faults;
  - dynamic areas mapped from RISC OS's memfds.

## 0.42
Core 0's counter access is left on when MWC is unloaded, so a program that reads it doesn't trap.

## 0.41 — interface level 12
User mode on core 0 may read the generic counter (CNTVCT).

## 0.40
`*MWCInfo` lists the most costly forwarded SWIs; `*MWCInfo reset` clears the list.

## 0.39
JIT code syncs (OS_SynchroniseCodeAreas with a range) are done by address only, with no whole-cache wipe. Sync counts appear in `*MWCInfo`.

## 0.38
OS_SynchroniseCodeAreas is done on the worker itself. MWC's worker-answered SWIs return with V clear.

## 0.37
Futex waits that didn't sleep are counted by reason.

## 0.35–0.36
Fixes from the independent review:
- the hold/park race;
- callback bookkeeping and nesting;
- idle workers leave a task's table before it is freed;
- the serve nesting guard ignores a stale mark.

## 0.33–0.34 — interface level 11
- 255 live threads.
- Idle workers sleep without the timer's events unless a deadline is pending.
- (0.34 put `MWC_Info` r6 back to 0.)

## 0.25–0.32
- **`*MWCWatchdog`:** a worker draws core 0's state on screen when core 0's ticker stops (for hard locks). The record grew with each version: IRQ frame, SWIs on the SVC stack, GIC state.
- **`*MWCProbe`** tries other tasks' GPU waits.
- **0.28:** idle workers leave a task's private table before it is freed.

## 0.19–0.24
Forwarded SWIs are served inside V3DRender's marked GPU waits (UpCall 6), with a series of fixes for nested waits:
- probes with timeout 0;
- no blocking wait inside another;
- no GPU close inside another thread's wait.

## 0.18 — interface level 10
`MWC_Info` r9 is the address of the "serving" word.

## 0.15–0.17
- **0.15 (interface level 9):**
  - worker threads see slot growth at once;
  - `MWC_CurrentCore`.
- **0.16:** `*MWCInfo` shows how long forwarded SWIs wait for core 0.
- **0.17:** Core0Wait doesn't sleep while a callback is pending.

## 0.10–0.14
- **0.10:** the last three thread faults are kept for `*MWCInfo`.
- **0.11:** RMKill and RMLoad are refused while a task that used MWC is running.
- **0.12 (interface level 8):** serving is bounded to 40% of each 10 ms.
- **0.13–0.14:** core-0 pc sampling.

## 0.09 — interface level 7
`MWC_SetForwardWord`, a Wimp poll word set when a worker forwards a SWI.

## 0.08 — interface level 6
`MWC_ThreadSuspend` and `MWC_ThreadResume`.

## 0.06–0.07 — interface level 5
- `MWC_CacheOp` on any core.
- `MWC_Core0Wait` for UnixLib.
- PagesSafe returns at once when no task has private tables.

## 0.03–0.05 — interface levels 2–4
- **Level 2:**
  - time accounting;
  - `MWC_ReadStats` and `MWC_EnumThreads`;
  - the !Cores task manager.
- **Level 3:** thread names, parents and time per core.
- **Level 4:** core 0's time per Wimp task.

## 0.02
`OS_CallASWI`/`OS_CallASWIR12` are resolved on the workers, and r1–r3 are kept in core-0 SWIs.

## 0.01 — interface level 1
- **The module:**
  - cores 1–3 started through HAL_SMPStartup;
  - one run queue with 1 ms slices;
  - futex wait and wake and yield on the workers;
  - other SWIs forwarded to core 0 in the task's turn;
  - a private application-space table per task;
  - aborts stop only the faulting thread.
- **Interface frozen at level 1:**
  - timed futex waits;
  - the fault word;
  - `MWC_ReadCounter`;
  - a re-chained exit handler;
  - TPIDRURW saved per thread.

---
Copyright (c) 2026 Andrew Youll. MIT licence (see [LICENSE](LICENSE)).
