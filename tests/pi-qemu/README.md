# MWC on an emulated Raspberry Pi 2 and Pi 3 (QEMU)

Copyright (c) 2026-2027 Andrew Youll. MIT licence (see LICENSE).

RISC OS's Raspberry Pi ROM, without a desktop, on QEMU 8.2's `raspi2b` and `raspi3b`. It starts MWC and runs programs, and everything printed comes out of the serial port. For finding mistakes in the Pi 2 and 3 code before a real one is used.

- **`patch.py`** makes `q1.img` from `rom.img` (a BCM2835 ROM, 5.31; the addresses in it are for one build of ours). It goes round what QEMU lacks: the USB power request, byte reads of the interrupt controller, and the USB, VCHIQ, sound and SD drivers. `desk.s` takes the Desktop's place: it copies files from `&3E000000` to a RAM disc and runs `Go`.
- **`stub32.s`** does what a Pi 3's firmware does: each core from 64-bit EL3 to 32-bit Hyp mode, at 19.2 MHz. QEMU's Pi 3 otherwise starts in 64-bit mode.
- **`files.py OUT NAME=TYPE=FILE ...`** packs the files; **`run.sh pi2|pi3 OUT`** starts one; the output is in `pi2.ser` or `pi3.ser`.
- **MWC** has to be the test build: `--defsym PI3TEST=1`.

**What it can't show:** caches, memory ordering, speed, heat and the processors' own faults. Programs that need a network, a disc or the Wimp can't be run.

**1 January 2027:** on both, all three cores start; `Slice` (six threads taking turns on three cores), MWCJobs' `TestB` and `tests/kernelswi` pass.

## Errata (Arm's notices, for the processors in a Pi)

| | Number | What it means for MWC |
|---|---|---|
| Cortex-A53 r0p4, Pi 3 | 855873: an eviction may pass a cache clean | CPUACTLR.ENDCCASCI is set on the cores MWC starts (`src/stage1.s`) |
| | 855872: a store exclusive may succeed when it shouldn't (rare) | nothing done; to be looked at |
| | 845719, 843419, 835769 | 64-bit code only: not RISC OS |
| Cortex-A7 r0p5, Pi 2 | 814220: L1 and L2 set/way cleans out of order | MWC cleans only L1 by set/way, with a DSB before and after |
| | 823274: a failed conditional load (rare) | no cure exists |
