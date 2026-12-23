# For AI coding agents

Copyright (c) 2026 Andrew Youll. MIT licence (see [LICENSE](LICENSE)).

**Making a program use MWC?** Read [`docs/AI-GUIDE.md`](docs/AI-GUIDE.md) and
follow it. The two rules that matter most:

1. **The program must work on one core, without MWC,** and give the same
   results. MWC is something it uses when it's there.
2. **Only one multicore module may be loaded at a time.** Don't start the
   processor's other cores yourself, and don't load or bundle a multicore
   module, MWC included. Two at once crash RISC OS.

**Changing MWC itself?** Read [`README.md`](README.md) and
[`INTERFACE.md`](INTERFACE.md) first. A mistake here crashes the whole machine,
so don't say a change works until it has run on RISC OS.

**Diagrams:** every diagram that `art/diagram.py` makes, and the benchmark chart,
stays on the front page (`README.md`). When a change makes one wrong, update it
in the same change, then run `art/diagram.py` and `art/stamp.py`. `release.py`
stops if a diagram is missing from the README or out of date.
