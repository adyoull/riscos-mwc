# DDE C's floating point on the workers, with Stuart Swales' apcs_softpcs

`sfptest.c` runs each operation and function on core 0, then in an MWCJobs job on the workers, and compares the answers bit for bit. `fpamand.c` times the same picture with ordinary (FPA) doubles. Results: `results-pi4-29dec.txt`.

Build with the DDE. The library isn't here: it's in `linpack.zip`, from Stuart Swales' website (Apache licence).

    cc -c -apcs 3/32bit -IC: -o o.mwcjobs c.mwcjobs
    cc -c -c99 -apcs 3/32bit/softfp -IC: -o o.sfptest c.sfptest
    link -aif -o sfptest o.sfptest o.mwcjobs o.apcs_softpcs_float_lib o.apcs_softpcs_lib C:o.stubs

The linker's "calling standard conflict" warnings are expected.

Copyright (c) 2026 Andrew Youll. MIT licence (see [LICENSE](../../LICENSE)).
