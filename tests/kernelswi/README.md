# `mwcj_kernel_swi` and `mwcj_kernel_swi_c`

Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

**`swit <a file to make>`** (`swit.c`) checks them on core 0 and then in 64 items of a job: that `in` isn't changed, that an error is the one the C library's `_kernel_swi` gives, and that `OS_BGet` gives a byte with C clear, and C set at the end of the file, as `_kernel_swi_c` does. It also checks that every item ran on a worker core. It ends with "passed" or "FAILED". Without MWC it says that the worker cores weren't tested. It needs MWC 1.18 or later: before that, C came back wrong on a worker.

Copy `swit.c` to `c.swit`, with a directory `o` beside `c`. Build it on RISC OS after the DDE's `!SetPaths` and MWCJobs' `SetPath`:

```
cc -c -apcs 3/32bit -IC:,MWCJobs: -o o.swit c.swit
link -aif -o swit o.swit MWCJobs:o.MWCJobsLib C:o.stubs
```

`OS_BGet` gives C once at the end of a file; the next read there is an error. So each item sets the file's pointer first, inside a lock.
