# MWC 0.02: user-mode threads on the worker cores

One relocatable module (`mwc.s`, GNU assembler), built from the PiMWC gate
prototypes. 0.01 has the native platform layer for the Raspberry Pi 4 only
(generic timer; timer PPIs numbered as the BCM2711 HAL numbers them).

**SWI chunk &5E700 and errors &81A500 are placeholders, not allocated.**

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
Frozen as level 1: see `INTERFACE.md` (the contract). The table below is a summary.

## SWIs (chunk base + n)
| n | Name | In | Out |
|---|---|---|---|
| 0 | MWC_Info | | r0 version (1), r1 worker cores, r2 timer Hz, r3/r4 CNTVCT anchor, r5 monotonic cs at the anchor, r6 thread-pointer register (0 = TPIDRURO), r7 chunk |
| 1 | MWC_ThreadCreate | r0 entry (bit 0 = Thumb), r1 argument, r2 stack top, r3 flags (0), r4 thread pointer | r0 handle |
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

## Results
`results/`: Pi 4, stock 5.31 ROM, through TestAgent, 30 Nov 2026. See
`PIMWC-DESIGN.md` (MWC 0.01).
