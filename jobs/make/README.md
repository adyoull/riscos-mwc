# Making MWCJobs

Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

`../MWCJobs` is the package as it's given out. These are the parts it's made from.

1. The engine: `arm-riscos-gnueabihf-as mwcjobs.s -o e.o; arm-riscos-gnueabihf-objcopy -O binary e.o engine.bin`
2. `python3 genwords.py engine.bin` puts its 133 words into `mwcjobs.c` and
   the first 119 into `MWCJobs.bas` (the last 14 are for
   `mwcj_kernel_swi`, C only), and writes the BASIC files with line numbers (`,fd1`).
3. In BASIC, `TEXTLOAD` each `,fd1` file and `SAVE` it: `LIBRARY` needs BASIC's
   own format.
4. `o.MWCJobsLib`, `MandelC` and `ExamplesC` are built on RISC OS with `BuildDDE`.
