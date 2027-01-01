# MWC 1.35: user-mode threads on the worker cores

> [!CAUTION]
> **Only run one multicore module at a time.** Don't load MWC together with any other module that uses the processor's other cores. They can't share them: the hardware won't work properly, and RISC OS will crash.
>
> To change from one to another, swap them in your boot sequence and restart.

MWC (MultiWorkerCores) runs programs' threads on a multicore machine's other cores under the stock RISC OS 5 ROM, using modules only. Core 0 keeps running RISC OS, the desktop and every task, as it always has; only the threads a program sends out run on cores 1–3 (just core 1 on a dual-core CPU). **MWC manages those threads pre-emptively, with priorities, while RISC OS itself stays co-operative.** UnixLib (5.0.3.13 and later) puts a program's pthreads on the workers when the program opts in; MWCJobs does the same for DDE C and BBC BASIC programs without UnixLib.

- **Version:** 1.35 (build 135, 30 Dec 2026), **the seventh beta**: [`RELEASE-NOTES-1.35-beta.md`](RELEASE-NOTES-1.35-beta.md) says what to try, how to install it, and the known problems. Since 1.05 the version is the build number: `MWC_Info` r0 = 135.
- **Interface:** level 17 ([`INTERFACE.md`](INTERFACE.md)): 1.20 added cleaning every core's L1 cache (`MWC_CacheOp` 4), for drivers. 1.17 added thread priority (level 16).
- **What changed in each version:** [`CHANGELOG.md`](CHANGELOG.md), and what it did to the speed: [`docs/BENCHMARKS.md`](docs/BENCHMARKS.md).
- **For application writers:** [`docs/DEVELOPER-GUIDE.md`](docs/DEVELOPER-GUIDE.md) (the full guide, with examples) and [`docs/APP-GUIDE.md`](docs/APP-GUIDE.md) (how to keep worker threads fast). For DDE C and BBC BASIC, without UnixLib: [`jobs/MWCJobs/Guide.md`](jobs/MWCJobs/Guide.md). DDE C programs that use `float` or `double` need [MWCCLib](https://github.com/adyoull/riscos-mwcclib) as well.
- **For AI coding agents:** [`docs/AI-GUIDE.md`](docs/AI-GUIDE.md), one file to copy into your own project. It makes working on one core, without MWC, the first rule, and comes with a [checker](docs/examples/check-single-core-safe.sh).
- **SWI chunk &5B140 (prefix MWC) and error block &824400** were allocated by ROOL on 17 Dec 2026; builds up to 100 used the placeholders &5E700 and &81A500. ROOL also reserved the module name MWC, the app name Cores and the commands MWCInfo, MWCKill, MWCProbe and MWCWatchdog.
- **Licence:** MIT ([`LICENSE`](LICENSE)).

![How MWC works](docs/images/mwc-how-it-works.png)

With UnixLib, a program chooses which of its threads go to the worker cores:

![Where does a new thread run?](docs/images/mwc-where-threads-run.png)

Without UnixLib, MWCJobs shares a job out between them:

![How MWCJobs runs a job](jobs/MWCJobs/images/mwcjobs-how-it-works.png)

## Only one multicore module

![Only one module can run the cores](docs/images/mwc-one-module.png)

- **One module owns the cores.** Any number of programs can share MWC, but a second multicore module can't run beside it.
- **Programs are written for one module.** One made for a different multicore module gets no cores from MWC. An MWC program runs on one core with that module.
- **More:** [the developer guide](docs/DEVELOPER-GUIDE.md#2-one-module-runs-the-cores).

## What it looks like

!Cores on a Raspberry Pi 4 with all three worker cores busy, while core 0 keeps the desktop quick:

![!Cores with three worker cores busy](jobs/MWCJobs/images/cores-resources-mwcjobs.png)

Its Threads tab shows each program's threads, the core each is on and its priority:

![The Threads tab of !Cores](jobs/MWCJobs/images/cores-threads-mwcjobs.png)

With more than four cores, as RISC OS on Linux can have, each core gets a small card. This is eight cores in an emulator:

![!Cores showing eight cores](docs/images/cores-8-cores.png)

The MWCJobs demo in BBC BASIC, on a Pi 4 and on an ARMX6. The title gives the time on one worker core and then on all three:

![The BASIC demo on a Pi 4](jobs/MWCJobs/images/mwcjobs-basic-pi4.png)

![The BASIC demo on an ARMX6](jobs/MWCJobs/images/mwcjobs-basic-armx6.png)

## Benchmarks

![Speed on one core and with MWC, on the Pi 4 and the ARMX6](docs/images/mwc-benchmarks.png)

The same programs and files on both machines. Each pair is one core, then with MWC:

| Test | Pi 4 | Faster | ARMX6 | Faster |
|---|---|---|---|---|
| MWCJobs Mandelbrot, BBC BASIC (assembler) | 1.02 to 0.34 s | 3.0x | 3.69 to 1.23 s | 3.0x |
| MWCJobs Mandelbrot, DDE C | 2.57 to 0.86 s | 3.0x | 5.65 to 1.88 s | 3.0x |
| MWCJobs Mandelbrot, VFP | 0.52 to 0.17 s | 3.0x | 2.57 to 0.90 s | 2.9x |
| sysbench `cpu`, 4 threads (events a second) | 130 to 392 | 3.0x | 59 to 165 | 2.8x |
| 7-Zip 26.06, decompressing, 4 threads (MIPS) | 2,331 to 6,103 | 2.6x | 939 to 2,322 | 2.5x |
| 7-Zip 26.06, compressing, 4 threads (MIPS) | 1,998 to 4,144 | 2.1x | 738 to 1,642 | 2.2x |
| x264 720p encode (frames a second) | 10 to 27 | 2.6x | 3.5 to 7.8 | 2.2x |
| AV1 1080p decode, `ffmpeg` and dav1d (frames a second) | 23 to 56 | 2.4x | 7.9 to 17.7 | 2.2x |
| VP9 1080p decode, `ffmpeg` (frames a second) | 39 to 84 | 2.2x | 13 to 27 | 2.0x |
| Lumen, thumbnails of 8 photos | 3.58 to 1.52 s | 2.4x | 3.86 to 1.35 s | 2.9x |
| Lumen, exporting 8 photos | 9.28 to 6.57 s | 1.4x | 24.0 to 14.5 s | 1.7x |

- **When:** the ARMX6 figures, and the Pi 4's for MWCJobs and Lumen, are from 22 December with MWC 1.18. The Pi 4's sysbench and 7-Zip figures are from 8 December (MWC 0.40), and its video figures from 1 December (MWC 0.04). sysbench and 7-Zip were run again on 1.18 to 1.24 on 26 December, on both machines, and MWC's side is within a few per cent of these. The rest haven't been measured again.
- **"One core"** is core 0 alone, or one worker core for the BASIC and DDE C Mandelbrots.
- **The ARMX6's clock:** its one-core runs without MWC threads are at 1020 MHz, and MWC's runs were at 948, the default then (see [the clock cap](#the-armx6s-clock-cap)). So its gains include that 7% handicap. There were no supply dips in any of these runs.
- **Lumen's thumbnails** are nearly as fast on the ARMX6. It reads the photos from an SSD and the Pi 4 from an SD card, which probably helps.
- **A program needs work it can split.** One that does everything in a single thread gains little or nothing, and one that keeps asking RISC OS for things (reading files, say) gains less: core 0 still does that part.

### From version to version

![MWC from version to version](docs/images/mwc-progress.png)

- **Calculation runs at the same speed on every version** from 1.18 to 1.24, and so do 7-Zip and sysbench (its threads test gained 7% on the Pi 4).
- **1.24 suspends a thread 200 to 300 times quicker,** and cleaning every core's cache no longer fails when a worker is busy with new code.
- **One thing got slower on purpose:** a code sync without a range now cleans every core's cache, because the old one could miss some. With a range, up to 1 MB, it costs the same as before.
- **1.27 runs at 1.24's speed:** sysbench, 7-Zip and MWC's own costs, measured on both machines.
- **1.35 runs at the same speed on the Pi 4.** On the ARMX6 programs are 7 to 11% slower with MWC, as [its clock is held lower](#the-armx6s-clock-cap). Giving memory out while a big program has threads is far quicker.
- **All the figures, every loss and the reasons:** [`docs/BENCHMARKS.md`](docs/BENCHMARKS.md).

## Three months of work

MWC is the result of three months of work, from late September to late December 2026.

| When (2026) | What |
|---|---|
| Late September | First design notes: running a program's heavy work on the other cores |
| October | A full design with a model of it: RISC OS stays on core 0, computation goes to cores 1 to 3 |
| Early November | Trials with an SMP ROM, built on Jeffrey Lee's SMP work |
| 30 November | MWC 0.01: worker cores on the stock ROM, from one module |
| Early December | FFmpeg, 7-Zip and sysbench using it; the RISC OS on Linux build |
| Mid December | The i.MX6 build, for the ARMX6; ROOL allocates the SWI chunk |
| 22 December | 1.18, the first beta |
| 23 December | 1.19, the second beta: long file reads on a worker no longer stop the desktop |
| 24 December | 1.20, the third beta: a quick way to clean every core's cache, for graphics drivers |
| 25 December | 1.21: a memory error that arrives late no longer stops the wrong program's thread |
| 26 December | 1.24, the fifth beta: threads stop in microseconds, wakes stay in their own program, and memory can grow and shrink under them |
| 28 December | 1.27, the sixth beta: the worker cores carry on if RISC OS crashes while it's moving memory |
| 30 December | 1.35, the seventh beta: page moves no longer slow a machine with a big threaded program, a failed call keeps its own error, and MWC loads wherever `!Cores` is |

## Builds

| Build | File | Machines | How the cores are reached |
|---|---|---|---|
| Native, Cortex-A72 | `dist/MWC,ffa` (`Modules.Pi4`) | Raspberry Pi 4 (BCM2711 HAL) | generic timer, PPI 30 per core; HAL doorbell device |
| Native, Cortex-A9 | `dist/MWC-A9,ffa` (`Modules.iMX6`) | i.MX6 Quad, Dual, DualLite and Solo boards (the ARMX6) | EPIT2 as the counter, each core's private timer for slices (following the CPU clock, 1.11); SGI 0 doorbells written to the GIC (1.11) |
| RISC OS on Linux | `rol/MWC,ffa` (`Modules.Linux`) | RISC OS on Linux (QEMU, Pi) | Linux threads in a helper process per task ([`rol/src/README.md`](rol/src/README.md)) |

All three have the same module name, SWIs, interface level and version number, so a program behaves the same on each.

**Building the native modules:** `./build.sh` (GNU binutils, `arm-none-eabi-as/ld/objcopy`). It writes both `dist/MWC,ffa` and `dist/MWC-A9,ffa` from `mwc.s` and the files it includes, in [`src/`](src/README.md) (the A9 one with `--defsym PLAT_A9=1`), and makes the help string and `MWC$Version` from `BUILD`. The ROL module: `make` in `rol/src` (needs the riscos-crossdev toolchain).

## Installing

- **Programs are written for one multicore module.** One made for a different module gets no cores from MWC, and an MWC program runs on one core with that module. [More](docs/DEVELOPER-GUIDE.md#programs-belong-to-one-module-or-the-other).
- **Only one multicore module at a time.** With two, RISC OS will crash ([why](#only-one-multicore-module)). To change from one to another, swap them in your boot sequence and restart.

- **There are two folders called `!Cores`,** and each has its own place (in the release's zip they are `Resources.!Cores` and `Utilities.!Cores`):

  | Copy | To | What it is |
  |---|---|---|
  | `cores/Resources/!Cores` | `!Boot.Resources` | MWC itself: the three modules (`Modules.iMX6`, `Pi4` and `Linux`) and `LoadMWC`, which loads the one that fits the machine. **Leave it there:** MWC loads from it at start-up. |
  | `cores/Utilities/!Cores` | `Utilities`, or anywhere except `!Boot.Resources` | The desktop monitor. Move it or delete it as you like: MWC still loads. |

  Up to 1.27 the modules were inside the desktop `!Cores`, so moving it stopped MWC loading. Each module checks the machine first and refuses on one that isn't its own, so the same copy works on a Pi 4, an i.MX6 board and RISC OS on Linux. !Cores 0.6.4 shows up to 16 cores, each thread's priority (Menu on a thread sets it) and, from a click in the Tasks tab, a task's details. If MWC isn't loaded, it says what's missing.

- **At start-up:** copy `cores/PreDesk-MWC` to `!Boot.Choices.Boot.PreDesk`. It runs `LoadMWC` in `!Boot.Resources.!Cores`.
- **Updating from 1.27 or earlier:** copy all three, `Resources.!Cores` first, over any old ones.
  - If your old start-up file has another name (`MWC`, say), delete it. If you had set `MWC$ClockCap` in it to less than 852, set it again in the new one. Leave out a 948.
  - You can delete the `Modules` folder in your old desktop `!Cores`.
  - If you do only some of this: an old `PreDesk-MWC` works while the desktop `!Cores` is in `Utilities`, but not once it's moved.

  ![Which MWC loads](docs/images/mwc-which-build.png)

- **Loading by hand:** `*RMLoad` the module for the machine, e.g. `*RMLoad <Boot$Dir>.Resources.!Cores.Modules.Pi4`. MWC refuses to load where it can't run (beside the SMP module, without the timer it needs, with long-descriptor page tables), so a loaded MWC always has at least one worker core. From 1.16 each build also checks the machine before touching any hardware: the native builds refuse on RISC OS on Linux, the A9 build on a Cortex-A9 that isn't an i.MX6 (it checks the chip's private memory region, then its ID register), and the RISC OS on Linux build without IXSupport. From 1.19 the Pi 4 build refuses on a Pi 2, Pi 3 or Zero 2 (error 39) and on a board that isn't a Pi (error 38); 1.18 didn't check.
- **Updating:** a newer build loaded over a running MWC moves the worker cores to the new code with no restart, as long as no MWC thread is alive. While one is (or MWC still counts one, from a program that was killed), the load is refused with "The worker cores run a different MWC". Quit the programs that use MWC, or reload the running build once to clear its count, then load the new one.
- **The ARMX6:** `LoadMWC` picks the A9 build. Its clock cap (below) is on by default, because that board's supply can't hold four busy cores at 1020 MHz.

## How it works

- **Starting the cores:** MWC starts cores 1–3 through HAL_SMPStartup. Their code and data go in a worker block that stays in the RMA; `MWC$Workers` names it, so a reload uses the running cores again.
- **Threads:** a control block each, with the whole user context (r0–r15, CPSR, VFP/NEON), a thread pointer, and its task's private copy of the application-space page table, so a worker sees the task's memory whichever task core 0 has paged in. Lazy task swapping is left on (build 84): MWC takes the pages core 0 hasn't mapped from the kernel's own list, without touching them (1.22).
- **Scheduling:** one run queue (256 slots) and a 1 ms slice per core. A thread keeps the core it last ran on when it can, and a lone busy thread runs on at its tick when nothing else could use the core (build 55). Idle workers sleep in WFI and are woken by doorbells. On the i.MX6 the slice follows the CPU's clock, which MWC reads every 2 cs, and doorbells are written straight to the GIC (1.11).
- **Stopping one (1.24):** suspending or killing a running thread rings its core's doorbell, so it stops in 1 to 4 µs. Before, it ran on to its next 1 ms tick.
- **On the worker, with no trip to core 0:** futex wait and wake, Yield, ThreadExit, CacheOp, CurrentCore, ReadCounter, ResumeContext, OS_ReadMonotonicTime (1.07) and OS_SynchroniseCodeAreas for a range.
- **Other SWIs are forwarded:** the thread comes off its core (state 6) and core 0 runs the SWI, X form, from a callback: in the task's own turn, or in any task's turn when the SWI needs no Wimp context and passes no pointer into application space (level 13). Serving takes at most 40% of each 10 ms while core 0 has other work, and is unlimited while the task only waits for its threads. After serving for that long, or running one long SWI, core 0 has the next 2.5 to 10 ms to itself, unless every task is idle (1.19).

  ![A SWI from a worker thread](docs/images/mwc-forwarded-swi.png)

- **Faults** (data aborts, undefined instructions) stop only that thread, which UnixLib reports as a signal on core 0. From level 14 a task can have its own handler run on the faulting thread and resume it (`MWC_SetFaultEntry`, `MWC_ResumeContext`); Java's null checks use this.
- **Task end:** MWC chains onto the task's exit handler when it first makes threads, so a program that exits stops its threads first. Wimp_CloseDown keeps them until OS_Exit while MWC's handler is still in place (build 88), and Service_NewApplication and `MWC_TaskExit` end them too. RMKill is refused while a task with threads is alive.
- **Page moves** (Service_PagesUnsafe/Safe: PMP claims by page number, areas needing specific pages, the GPU and VPU):
  - **narrowed holds, the default from 1.09:** only the threads of tasks whose tables map a moving page are held, and their cores' doorbells stop them at once. Threads of other tasks never stop. `*Set MWC$PageHold all` before loading holds every thread for every move, as 1.07 did;
  - **the caches first (1.08):** each moving page a thread may have cached is written back and dropped from every cache before the kernel copies it. Without this, a page the kernel saw as not mapped was copied uncached, so the threads' last writes were lost or turned up in another page (the bug in every build before 1.08);
  - **patched in place (1.09):** at Safe, only the table entries found at Unsafe are rewritten, and the TLBs are invalidated on every core.
  - Threads are stopped for 20 µs per move on the Pi 4 and 99 µs on the ARMX6 in MWCTest46 (1.09; 893 and 390 µs with 1.07).
  - **finding the tasks (1.12):** the scan of the private tables takes 60 µs per move on the Pi 4 and 245 µs on the ARMX6 (94 and 463 µs with 1.09).
  - **most pages need no scan (1.35):** a map with a bit for each page says at once that no threaded program has it. With a 300 MB program, giving out a free page takes 14 to 19 µs on the ARMX6 and about 83 on the Pi 4; a test build without the map took over 2,000 on the ARMX6. A slot that has just grown, and a program that has ended, no longer stop every core.

  - **If the move never ends (1.27):** RISC OS crashed inside it. MWC gives it up after 3 seconds and lets the threads go on; before, they were held until a restart.

  ![A page move with threads running](docs/images/mwc-page-move.png)

- **The CPU clock:** while workers have work, MWC holds Portable's 'slow' speed at 'fast', so threads don't run at the idle speed while their program sits in Wimp_Poll (build 78). On the i.MX6 it also caps the clock while any MWC thread is alive (852 MHz unless `MWC$ClockCap` or `*MWCClockCap` says otherwise): see [The ARMX6's clock cap](#the-armx6s-clock-cap).
- **The i.MX6's memory (1.15):** the ROOL HAL leaves the L2C-310's prefetch off, so the A9 waited out the whole DRAM latency on every cache miss. MWC turns data prefetch on at load: main-memory reads on the ARMX6 went from 139 to 393 MB/s.
- **The i.MX6's clock (1.10):** the ROOL HAL leaves the GPT (its centisecond timer) stopping in the SoC's WAIT mode, so RISC OS's clock lost the time the machine spent idle (ROOL ticket #526). MWC's A9 build sets the GPT's WAITEN bit when it loads; `*MWCInfo` shows GPT_CR before and after.
- **Cortex-A9 specifics:** the counter is EPIT2, read through a seqlock; user-mode CNTVCT reads on core 0 and the workers are answered by MWC, so `MWC_Info` r2 is the rate as on the Pi; the A9 errata bits Linux sets are set on every core (build 95). When a big slot's threads end, the L2C-310 is cleaned by way, once, with the workers held (1.12; it needs the L2C-310 at r3p1 or later).

## The ARMX6's clock cap

The ARMX6 isn't reliable at the 1020 MHz RISC OS runs it at: the chip is rated for 996. With four busy cores and the GPU its supply voltage dips, and a core sometimes gets an instruction wrong and crashes a program. So while any MWC thread is alive, MWC lowers the CPU clock, and sets the regulators to match. It gives the full speed back about a second after the last thread ends. Programs that don't use MWC always run at 1020 MHz, and **the cap doesn't protect them**: ioquake3 has crashed with the same fault with MWC not loaded.

The i.MX6 records each dip, and `*MWCVoltage` counts them ("ticks with a status bit set"). Measured on one ARMX6, with 0 A.D. fights unless it says otherwise:

| Cap | Voltage (ARM, SoC) | Result |
|---|---|---|
| None (1020 MHz) | 1250 mV | crashed within 30 seconds to 3 minutes |
| 948 MHz set through RISC OS, before MWC had a cap (17 Dec) | 1225 mV | three fights crashed after 9 to 14 minutes; dips weren't counted |
| 996 MHz | 1250 mV | 21 Dec: one 18-minute fight, no dips. 22 Dec: three clean runs, but 4 new dips |
| 948 MHz (the default from the 1.18 beta to 1.30) | 1225 mV | 21 Dec: four fights of 15 minutes or more: no dips, no faults. 22 Dec, the beta's module: a 17-minute game (about 3 minutes of heavy fighting): no dips, no crash. **30 Dec, the web browser Strada: up to 16 dips as one WebGL page (the Aquarium) loaded,** no crash |
| 900 MHz | 1225 mV | 21 Dec: one 15-minute fight, no dips. 30 Dec, the same page in Strada, three times: 25 dips, no crash |
| **852 MHz (MWC's default)** | 1175 mV | ten 15-minute fights: no dips, no faults. 30 Dec, Strada for a quarter of an hour, with the same page three times, web sites, a video and Octane: no dips |

- **The cap is 852 MHz again.** It was 948 from the 1.18 beta to 1.30, as the 0 A.D. fights had no dips there. Then a page that loads the four cores and the GPU together gave dips at 948, and at 900, but none at 852. Before 948, the test ARMX6 was set to 996 for a day. At 996 the dip count was still rising: 64 before that day's fights, 68 after them, and 83 by the evening's other tests. No crash was seen, but the runs that crashed on 17 December at higher speeds had hundreds of dips, and the ones with none didn't crash.
- **Only one board has been tried.** If a program using MWC crashes on yours, look at the dip count, and try a lower speed. If you had put `Set MWC$ClockCap 948` in `PreDesk-MWC`, take it out: it still counts.
- **What it costs:** pure calculation slows with the clock. In Strada, Octane gives 1,291 at 852, 1,335 at 900 and 1,412 at 948, so 852 is about 9% slower than 948. The Aquarium says 5 frames a second at all three, and about the same share of a video's pictures is shown (94 to 96%).

To choose another speed (648 to 996), put it in `PreDesk-MWC` before the line that runs `LoadMWC`:

    Set MWC$ClockCap 792

`*MWCClockCap 792` changes it at once, until the next restart. After an hour or so of real use, look at `*MWCVoltage`. If the count "with the clock capped" is going up, choose a lower speed. A lower cap doesn't help the ones "not capped": those came while no MWC thread was running.

## SWIs (chunk &5B140 + n)

Use the names (`SYS "MWC_..."`, `OS_SWINumberFromString`) or `MWC_Info` r7 + offset, never the chunk itself. Every register a SWI doesn't return is kept. The full contract, with every register, is [`INTERFACE.md`](INTERFACE.md).

| n | Name | Level | Where |
|---|---|---|---|
| 0 | MWC_Info | 1 | anywhere: r0 version (135), r1 worker cores, r2 counter Hz, r7 chunk, r8 level |
| 1 | MWC_ThreadCreate | 1 | core 0; a worker (through core 0) |
| 2 | MWC_ThreadExit | 1 | worker only |
| 3 | MWC_FutexWait | 1 | worker (sleeps); core 0 returns 2 |
| 4 | MWC_FutexWake | 1 | anywhere |
| 5 | MWC_Yield | 1 | worker |
| 6 | MWC_ThreadInfo | 1 | anywhere |
| 7 | MWC_ThreadFree | 1 | anywhere |
| 8 | MWC_Kill | 1 | anywhere |
| 9 | MWC_Park | 1 | core 0 |
| 10 | MWC_Resume | 1 | core 0 |
| 11 | MWC_TaskExit | 1 | core 0 |
| 12 | MWC_Refresh | 1 | core 0 |
| 13 | MWC_SetFaultWord | 1 | core 0 |
| 14 | MWC_ReadCounter | 1 (rate in r2: 15) | anywhere (on the worker itself from 15) |
| 15 | MWC_ReadStats | 2 | core 0 |
| 16 | MWC_EnumThreads | 2 | core 0 |
| 17 | MWC_SetThreadName | 3 | core 0; a worker (through core 0) |
| 18 | MWC_ReadThread | 3 | core 0 |
| 19 | MWC_ReadCore0 | 4 | core 0 |
| 20 | MWC_CacheOp | 5 (every core's L1: 17) | anywhere (on the calling core); r0 = 4 on core 0 only |
| 21 | MWC_Core0Wait | 5 | core 0 only |
| 22 | MWC_ThreadSuspend | 6 | core 0; a worker (through core 0) |
| 23 | MWC_ThreadResume | 6 | core 0; a worker (through core 0) |
| 24 | MWC_SetForwardWord | 7 | core 0 |
| 25 | MWC_CurrentCore | 9 | anywhere (on the worker itself) |
| 26 | MWC_SetFaultEntry | 14 | core 0 |
| 27 | MWC_ResumeContext | 14 | worker only |
| 28 | MWC_SetPriority | 16 | core 0; a worker (through core 0) |

Thread states: 0 queued, 1 running, 2 futex wait, 3 finished, 4 killed, 5 faulted, 6 waiting for core 0, 7 core 0 running its SWI, 8 suspended. Fault kinds: 1 undefined, 3 prefetch abort, 4 data abort, 6 SWI from Thumb.

## Commands

| Command | What it does |
|---|---|
| `*MWCInfo [reset]` | the worker cores, tasks, threads, faults (with the last fault's registers), late aborts by core (1.21), the SWIs worker threads sent to core 0 most, page-move holds and their timings; `reset` clears the SWI table |
| `*MWCKill <handle> \| all` | stops one thread (handle in hex) or all of them |
| `*MWCWatchdog [on [<s>] \| off \| test]` | a worker watches core 0, and draws a record on screen if its ticker stops (hard locks) |
| `*MWCProbe [on \| off \| auto]` | tries a worker thread's V3DRender GPU wait from any task's turn (auto: on with V3DRender 0.59+) |
| `*MWCHist [<n> \| freeze \| on \| find <address>]` | core 0's interrupt history (timer and doorbell interrupts, where core 0 was) |
| `*MWCWatch [<address> <length> \| off \| save <file>]` | finds writes into code pages |
| `*MWCDoorbell [on \| off]` | a test switch: off serves threads' SWIs from the ticker instead of the doorbell interrupt |
| `*MWCClockHold [on \| off]` | whether MWC may hold 'slow' at 'fast' while workers have work |
| `*MWCClockCap [<MHz> \| off]` | i.MX6 only: caps the CPU clock while MWC threads live |
| `*MWCL2Prefetch [<hex>]` | i.MX6 only: shows or sets the L2C-310's Prefetch Control (MWC sets data prefetch, `&1000000F`, at load) |
| `*MWCVoltage [+<mV> \| off]` | i.MX6 only: a test aid that raises the regulator targets |

On RISC OS on Linux, `*MWCInfo` and `*MWCKill` work as above; the others are accepted and say they aren't needed there.

## System variables

| Variable | Set by | Meaning |
|---|---|---|
| `MWC$Version`, `MWC$Level`, `MWC$Cores` | MWC, while loaded | e.g. `1.35`, `17`, `4` (worker cores + 1), for Obey files, launchers and BASIC |
| `MWC$Workers` | MWC | the worker block's address, so a reload finds the running cores |
| `MWC$PageHold` | you, before loading | unset or `narrow`: narrowed page-move holds (the default from 1.09); anything else, e.g. `all`: every thread held for every move |
| `MWC$ClockCap` | you, before loading (i.MX6) | the cap in MHz (852 when unset), or `off` |
| `MWC$L2Prefetch` | you, before loading (i.MX6) | `off` or `0`: leave the L2's prefetch off (MWC turns data prefetch on otherwise) |
| `MWC$HistFrozen` | MWC | the tick of a `*MWCHist freeze`, 0 while recording |
| `MWC$A9Emu` | MWC (i.MX6) | the kept block that answers user-mode counter reads on core 0 |

## Known limits

- **Machines:** the Pi 4 and i.MX6 Quad, Dual, DualLite and Solo boards (native), and RISC OS on Linux. Other multicore boards, other Cortex-A9 boards included, need their own platform layer (timer, interrupt numbers, doorbells); MWC refuses to load on them.
- **255 live threads** at once, across all tasks.
- **A non-X SWI** from a worker thread comes back with V set rather than raising the error. **SWIs from Thumb code** stop the thread (fault kind 6).
- **Wimp_Poll and Wimp_PollIdle** from a worker are refused (error &82441B): a Wimp task polls from core 0.
- **Page-move holds** fall back to holding every thread for moves of more than 4 pages, nested moves, pages the kernel maps above 512 MB, and a few other cases `*MWCInfo` lists.
- **The i.MX6's SCU diagnostic bit** for Cortex-A9 erratum 764369 doesn't take on the ARMX6 (it reads 0 after MWC writes it); MWC's own cache cleaning runs while the worker threads are held, so they can't touch the same memory at the same moment, which is what sets the erratum off.

## Tests and results

- `test/`: the BASIC tests MWCTest–MWCTest21 (`mwctest*.bas`), their Obey launchers, and the freestanding test job (`mjob.c`).
- `tests/a9/`: MWCTest19a–MWCTest53, run on the Pi 4 and the ARMX6 (MWCTest46 is the page-move test; MWCTest44 the JIT test; MWCTest40 core 0's registers and VFP; MWCTest47 and 48 priority; MWCTest49 suspend, kill and exit; MWCTest52 every core's L1, and the L2; MWCTest53 `*MWCInfo`'s late aborts); `MWCBandwidth.bas`, core 0's memory bandwidth (1.15); `soak-armx6.sh`, one round of the MWCTest44/46 soak.
- `jobs/MWCJobs/`: MWCJobs (now 1.35.1 beta, released on its own; MWC is still 1.35), a small library that lets native DDE C and BBC BASIC programs use the other cores, with demos, tested examples and a developer guide ([`Guide`](jobs/MWCJobs/Guide.md)); `jobs/make/` is what it's made from.
- `rol/test/`: the RISC OS on Linux tests (MWCL2–5, fres, exitt, MWCTest109k).
- `tests/io/`: how fast files are read on core 0 and on a worker, and how long the desktop waits (1.19); `tests/exit/`: `OS_Exit` from a worker thread; `tests/late/`: late aborts, with the module's own code in an emulator (1.21); `tests/capture/`: slots that grow and shrink (1.22); `tests/fixes124/`: 1.24's fixes in an emulator, and `mwcbench.c`, the benchmark each version is measured with; `tests/lostmove/`: a page move that never ends (1.27); `tests/errors/`, `tests/deadserve/`, `tests/pagemap/` and `tests/dips/`: a failed call's error, a crash inside a call, page moves, and the i.MX6's dips and clock cap (1.35); `tests/kernelswi/`: MWCJobs' `mwcj_kernel_swi` (1.35.1); `tests/iomap/` and `tests/rawmap/`: mapped I/O, and memory mapped with a Linux call, from a worker.
- `archive/`: the source of 0.44a, kept for reference; `mwc.s` with [`src/`](src/README.md) is the current one. `split.py` there cut the single file of 1.35 and before into `src/`.
- `results/`: outputs, from 30 Nov (0.01) to 30 Dec (`b135`: the 1.35 beta's tests, and its speed; `b127`: 1.27's page moves that never end, and its speed against 1.24; `progress`: 1.18 to 1.24 side by side, which `art/progress.py` turns into the chart and table; `b124`: 1.24's tests; `b122`: 1.22's growing slots, and Strada; `b121`: 1.21's late aborts; `b120`: 1.20's cache tests; `b119`: 1.19's file reading, `OS_Exit` and `pthread_join` tests; `b118`: 1.18 against 1.17; `b117`: 1.17's priority test on RISC OS on Linux in QEMU).
- The figures for each version (1.09's page moves, 1.10's clock fix, 1.12's faster scan, 1.15's bandwidth and the 0 A.D. and Octane comparisons, 1.16's machine checks, 1.17's priority test) are in its [`CHANGELOG.md`](CHANGELOG.md) entry.

## Other documents

- [`docs/DEVELOPER-GUIDE.md`](docs/DEVELOPER-GUIDE.md): the developer guide, from first steps to reference; its two example programs are in `docs/examples/`.
- [`docs/AI-GUIDE.md`](docs/AI-GUIDE.md): rules, recipes and checks for AI coding agents.
- [`jobs/MWCJobs/Guide.md`](jobs/MWCJobs/Guide.md): MWCJobs, for DDE C and BBC BASIC.
- **[MWCCLib](https://github.com/adyoull/riscos-mwcclib)** (its own project): lets DDE C programs use `float`, `double` and the maths functions on the worker cores, and makes them much quicker on core 0 too.
- [`docs/BENCHMARKS.md`](docs/BENCHMARKS.md): each version's speed, what got faster or slower, and why.
- [`RELEASE-NOTES-1.35-beta.md`](RELEASE-NOTES-1.35-beta.md): the current beta; `release.py` makes its zips. The earlier ones: [1.27](RELEASE-NOTES-1.27-beta.md), [1.24](RELEASE-NOTES-1.24-beta.md), [1.21](RELEASE-NOTES-1.21-beta.md), [1.20](RELEASE-NOTES-1.20-beta.md), [1.19](RELEASE-NOTES-1.19-beta.md), [1.18](RELEASE-NOTES-1.18-beta.md).
- [`docs/APP-GUIDE.md`](docs/APP-GUIDE.md): what keeps worker threads fast.
- [`docs/WHY-SLOWER-THAN-ONE-CORE.md`](docs/WHY-SLOWER-THAN-ONE-CORE.md): the 9 Dec design review of where threads waited on core 0, and what was done about each point.
- [`rol/src/README.md`](rol/src/README.md): the RISC OS on Linux build.
- `art/diagram.py`: makes the diagrams; `art/benchmarks.py` and `art/progress.py`: the two benchmark charts.

---
Copyright (c) 2026 Andrew Youll. MIT licence (see [LICENSE](LICENSE)).
