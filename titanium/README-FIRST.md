# The Titanium port

MWC on the Elesar Titanium (AM5728, two Cortex-A15 cores) is Martin Eastwood's port of MWC 1.21, from [RiscOSOne/MWC](https://github.com/RiscOSOne/MWC) (`a8c02fa`, MIT licence). His repository also has his own release, MWC-Power 1.21, and its results on a real Titanium. His test log is here: [`tests/Titanium.txt`](tests/Titanium.txt).

Here it has been brought up to MWC 1.36: the `PLAT_TI` parts of [`mwc.s`](../mwc.s) and [`src/`](../src/README.md), and [`titanium.inc`](../titanium.inc). `build.sh` in the top folder makes `dist/test/MWC-Ti`, **a test build that hasn't run on a Titanium yet**. How to try it: [`kit/ReadMe.txt`](kit/ReadMe.txt), or by hand [`TESTING.md`](TESTING.md). Who did what: [`CHANGELOG.md`](../CHANGELOG.md).

Copyright (c) 2026 Andrew Youll. MIT licence. Additions by Martin Eastwood.
