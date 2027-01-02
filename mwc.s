@ MWC (MultiWorkerCores) 1.36 (build 136, a test, 1 Jan 2027), interface level 17:
@ user-mode threads on the other cores of a multicore RISC OS machine, as a
@ relocatable module on the stock ROM. Native builds for the Raspberry Pi 4
@ (generic timer, GIC PPIs numbered by the BCM2711 HAL) and, with
@ --defsym PLAT_A9=1, the i.MX6 Quad/Dual/DualLite/Solo (Cortex-A9); see
@ build.sh. The version is the build number, BUILD below (since 1.05).
@ Begun 2026-11-30 (0.01, from the PiMWC gate prototypes). Assemble with GNU
@ as; link at 0; binary.
@ Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).
@ The Titanium (Cortex-A15, AM5728) build, --defsym PLAT_TI=1, is Martin
@ Eastwood's port (github.com/RiscOSOne/MWC, MIT): titanium.inc and the
@ PLAT_TI parts here. A test build.
        .syntax unified
        .ifdef PLAT_TI
        .equ TI_C1_CTRL, 0x800
        .equ TI_C1_STAT, 0x804
        .equ TI_C1_CLK, 0xa00
        .include "titanium.inc"
        .equ DOORBELL_WFI, 1
        .endif
        .ifdef PLAT_A9
        .equ DOORBELL_WFI, 1
        .endif
@ (b61) Two builds from this source: the default is the Raspberry Pi 4 one
@ (Cortex-A72, the ARM generic timer). --defsym PLAT_A9=1 builds the
@ Cortex-A9 one (i.MX6, e.g. the ARMX6): no generic timer (the global timer
@ is the counter, each core's private timer the slice), no hardware divide,
@ no Hyp mode. --defsym PLAT_TI=1 builds the Titanium one (AM5728): the
@ virtual timer, SGI 1. All share a module name, SWIs, version and interface.
        .ifdef  PLAT_A9
        .arch   armv7-a
        .fpu    neon
        .else
        .arch   armv7ve
        .fpu    neon-vfpv4
        .endif
        .arm

        .equ BUILD,      136               @ test build number (worker image)
        .equ VERSION,    BUILD            @ the version is the build: 105 = 1.05 (MWC_Info r0)

@ The source, in the order it is assembled. The order matters: the worker image (worker.s to
@ worker-a9.s) is copied and run as one block, and the literal pools follow the code that uses them.
        .include "src/platform.s"        @ macros for what differs between the Pi and the i.MX6: the counter, the timer and divides
        .include "src/defs.s"            @ the SWI and error bases, SWI numbers, the layout of every block (workspace, scheduler, cores, threads, tasks), and the shared macros
        .include "src/module.s"          @ the module header, its SWI names, *Commands and their help, the error blocks, and which Pi this is
        .include "src/init.s"            @ starting the module: the checks, the workspace and the system variables
        .include "src/init-a9.s"         @ i.MX6 only: its timers, errata, clock rate, and the counter emulation
        .include "src/start-cores.s"     @ starting the other cores, or taking them over from an older MWC
        .include "src/filters.s"         @ the Wimp filters, the time core 0 has for its threads, and MWC_ReadCore0
        .include "src/final.s"           @ stopping the module
        .include "src/print.s"           @ core 0: printing, and finding a task or thread
        .include "src/tasks.s"           @ core 0: stopping threads, and what is done when a program ends
        .include "src/tables.s"          @ core 0: the private page table each program with threads has
        .include "src/page-moves.s"      @ core 0: pages RISC OS moves or takes while threads run
        .include "src/hub.s"             @ core 0: the doorbell, callbacks, and the checks before RISC OS can be called
        .include "src/serve.s"           @ core 0: running SWIs for the worker cores
        .include "src/pace.s"            @ core 0: how much of its time the worker cores get, and its ticker
        .include "src/swis.s"            @ MWC_ SWIs made on core 0
        .include "src/service.s"         @ the service calls MWC answers
        .include "src/info.s"            @ *MWCInfo, and the ticker that runs every 2 cs
        .include "src/commands.s"        @ *MWCKill, *MWCWatchdog, *MWCDoorbell, *MWCL2Prefetch and *MWCClockHold
        .include "src/clock-a9.s"        @ the i.MX6: the clock cap and the supply voltage with their *Commands, and the L2 prefetch (on a Pi the commands only say no)
        .include "src/watch.s"           @ *MWCWatch, *MWCHist, *MWCProbe and the watchdog, on core 0
        .include "src/worker.s"          @ the worker cores: where they start, choosing a thread, and running it
        .include "src/sched.s"           @ the scheduler, which every core shares: the queue, futexes and deadlines
        .include "src/worker-swis.s"     @ the worker cores: SWIs done there, and sending the rest to core 0
        .include "src/worker-faults.s"   @ the worker cores: aborts, interrupts and the slice, and cleaning caches
        .include "src/wd-screen.s"       @ the worker cores: the watchdog and the report it draws
        .include "src/worker-a9.s"       @ i.MX6 only, every core: the L2 cache, doorbells, timers and divides
        .include "src/stage1.s"          @ the first code another core runs
