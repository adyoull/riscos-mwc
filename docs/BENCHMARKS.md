# MWC's speed from version to version

Copyright (c) 2026 Andrew Youll. MIT licence (see [LICENSE](../LICENSE)).

What each version made faster or slower, and why. For how much faster a program
is with MWC than on one core, see [Benchmarks in the README](../README.md#benchmarks).

![MWC from version to version](images/mwc-progress.png)

## In short

- **Calculation hasn't changed.** Three threads do exactly 3.0 times the work of
  one in every version, and sysbench and 7-Zip give the same figures from 1.18 to
  1.24, but for sysbench's threads test, which is 7% faster on the Pi 4.
- **1.24's gains are in stopping threads and cleaning caches:** hundreds of times
  quicker to suspend a thread, and no more failed cache cleans.
- **1.24's one big loss is a code sync without a range:** 11 times slower on a
  Pi 4 and 3.6 on an ARMX6, because it now does the whole job. Give a range and
  it's as fast as before for blocks up to 1 MB.
- **A few small operations cost more,** mostly 2 to 12% and about a microsecond at
  most. Syncing 8 MB of code costs 5 to 6% more, and cleaning 8 MB 4 to 5% more on
  the ARMX6. No real program measured here shows it.
- **1.35 is as fast as 1.27 on the Pi 4, and moves memory far quicker.** On the ARMX6 programs are 7 to 11%
  slower with it, from its lower clock: see [1.35 against 1.27](#135-against-127).

## 1.18 to 1.24, side by side

The same programs on every version, one after another on the same day (26
December 2026), two runs each in a different order. The figures are the middle
of the two. All five are released betas. 1.22 and
1.23 were test builds: see [memory that grows](#memory-that-grows-122).

### What programs see

| | 1.18 | 1.19 | 1.20 | 1.21 | 1.24 | |
|---|---|---|---|---|---|---|
| **Pi 4** | | | | | | |
| Three threads' work against one's | 3.0x | 3.0x | 3.0x | 3.0x | 3.0x | same |
| sysbench cpu, 4 threads (events a second) | 387 | 386 | 387 | 389 | 387 | same |
| sysbench memory, 4 threads (MiB a second) | 2,817 | 2,826 | 2,882 | 2,852 | 2,805 | same |
| sysbench threads, 4 threads (events a second) | 1,960 | 1,964 | 2,030 | 2,109 | 2,094 | 7% faster |
| 7-Zip compressing, 4 threads (MIPS) | 3,966 | 3,980 | 4,084 | 3,989 | 3,968 | same |
| 7-Zip decompressing, 4 threads (MIPS) | 6,058 | 6,053 | 6,090 | 6,054 | 6,052 | same |
| **ARMX6** | | | | | | |
| Three threads' work against one's | 3.0x | 3.0x | 3.0x | 3.0x | 3.0x | same |
| sysbench cpu, 4 threads (events a second) | 165 | 165 | 163 | 164 | 167 | same |
| sysbench memory, 4 threads (MiB a second) | 825 | 828 | 823 | 830 | 822 | same |
| sysbench threads, 4 threads (events a second) | 880 | 893 | 884 | 862 | 893 | same |
| 7-Zip compressing, 4 threads (MIPS) | 1,632 | 1,626 | 1,648 | 1,628 | 1,632 | same |
| 7-Zip decompressing, 4 threads (MIPS) | 2,317 | 2,320 | 2,319 | 2,320 | 2,320 | same |

"Same" means the difference is no bigger than between two runs of one version,
about 3%. We haven't looked into why sysbench threads gained on the Pi 4.

### What MWC itself costs

Times are in microseconds; less is better.

| | 1.18 | 1.19 | 1.20 | 1.21 | 1.24 | 1.18 to 1.24 |
|---|---|---|---|---|---|---|
| **Pi 4** | | | | | | |
| Suspend a running thread | 496 | 496 | 496 | 496 | 1.7 | **300x faster** |
| Kill one thread while another is busy | 125,001, error | 125,001, error | 125,001, error | 125,001, error | 1.4 | **works** |
| Clean every core's L1 (`MWC_CacheOp` 4) | none | none | 9.6 | 9.7 | 9.7 | new in 1.20 |
| The same while a worker syncs 8 MB of code | none | none | 204 | 205 | 10.5 | **19x faster than 1.21** |
| Code sync without a range, on a worker | 1.5 | 1.5 | 1.5 | 1.5 | 16.5 | **11x slower** |
| Code sync of 4 KB / 1 MB | 1.26 / 254 | 1.26 / 252 | 1.26 / 254 | 1.26 / 254 | 1.27 / 254 | same |
| Code sync of 8 MB | 441 | 443 | 441 | 441 | 469 | 6% slower |
| Clean 8 MB, core 0 / worker | 444 / 464 | 444 / 465 | 443 / 464 | 444 / 465 | 449 / 463 | same |
| Make and end a thread | 5.63 | 5.62 | 5.62 | 5.69 | 5.72 | 2% slower |
| Futex there and back, two workers | 0.31 | 0.28 | 0.28 | 0.28 | 0.28 | same |
| Clean 4 KB, core 0 | 0.53 | 0.53 | 0.54 | 0.53 | 0.56 | 5% slower |
| Wake an idle worker | 1.04 | 1.28 | 1.20 | 1.20 | 1.17 | 12% slower; not since 1.19 |
| SWI sent to core 0 | 4.8 | 3.5 | 3.2 | 3.3 | 3.7 | 20% faster; 13% slower than 1.21 |
| **ARMX6** | | | | | | |
| Suspend a running thread | 497 | 498 | 497 | 498 | 2.2 | **225x faster** |
| Kill one thread while another is busy | 125,002, error | 125,002, error | 125,002, error | 125,002, error | 3.3 | **works** |
| Clean every core's L1 (`MWC_CacheOp` 4) | none | none | 37 | 37 | 37 | new in 1.20 |
| The same while a worker syncs 8 MB of code | none | none | 4,340, 2 in 3 fail | 4,339, 2 in 3 fail | 43, none fail | **100x faster than 1.21** |
| Code sync without a range, on a worker | 18 | 18 | 18 | 18 | 65 | **3.6x slower** |
| Code sync of 4 KB / 1 MB | 21.3 / 5,426 | 20.4 / 5,218 | 20.4 / 5,218 | 20.4 / 5,201 | 20.5 / 5,240 | same |
| Code sync of 8 MB | 16,125 | 16,016 | 16,018 | 15,754 | 16,889 | 5% slower |
| Clean 8 MB, core 0 | 16,641 | 16,647 | 16,988 | 16,989 | 17,395 | 5% slower |
| Clean 8 MB, worker | 25,160 | 24,992 | 25,356 | 25,098 | 26,134 | 4% slower |
| Clean 4 KB, core 0 | 8.37 | 8.42 | 8.57 | 8.60 | 8.77 | 5% slower |
| Clean 4 KB, worker | 12.6 | 12.4 | 12.7 | 12.7 | 13.8 | 10% slower |
| Make and end a thread | 6.49 | 6.48 | 6.58 | 6.83 | 6.87 | 6% slower |
| Futex there and back, two workers | 3.8 | 3.8 | 3.8 | 3.8 | 3.7 | same |
| Wake an idle worker | 2.49 | 2.51 | 2.49 | 2.52 | 2.58 | 4% slower |
| SWI sent to core 0 | 6.6 | 6.7 | 6.7 | 6.7 | 6.7 | same |

And two that are right or wrong, on both machines:

| | 1.18 to 1.21 | 1.24 |
|---|---|---|
| `MWC_CacheOp` on memory not touched since a poll, or just added to the slot | refused, 20 of 20 | accepted, 20 of 20 |
| Wakes that went to another copy of the program | 1 in a run of 900 to 3,400 (1.21 and 1.22) | none in 13,000 (Pi 4) and 12,000 (ARMX6) |

## Why: the gains

- **Suspending a thread (1.24).** MWC used to mark the thread and wait. Its core
  only looked at its next tick, up to 1 ms away, so the average was half a
  millisecond. MWC now rings that core's doorbell. A garbage collector suspends
  every thread, so a browser or Java should pause for less time. That hasn't
  been measured in a real program yet.
- **Killing one thread (1.24).** MWC waited until every core was idle. If another
  thread was busy that never came, so it gave up after 125 ms with an error. Now
  it waits only for the core that runs that thread.
- **Cleaning every core's cache beside a code sync (1.24).** Every core has to
  answer. One in the middle of a big code sync had its interrupts off and
  couldn't: 5.1 ms for 1 MB on the ARMX6, more than the 5 ms MWC waits. A sync
  now stops at the next page, answers, and carries on.
- **Memory that isn't mapped in (1.24).** RISC OS leaves a program's pages
  unmapped after a poll until they're used. MWC took that for memory the program
  didn't have. It now maps them in.
- **SWIs sent to core 0 (1.19, Pi 4).** 1.19 changed how core 0 shares its time
  between these and its own work, which is the likely reason.

## Why: the losses

- **A code sync without a range (1.24).** Before, it cleaned only the cache of
  the core that asked. Code written on another core, or by a thread that has since
  moved, could be missed, and the processor would run stale instructions. It now
  has every core clean its cache, which takes a trip to core 0. **What to do:**
  call `OS_SynchroniseCodeAreas` with r0 = 1 and the range you wrote. Strada's
  recorded run on 1.22 never used the other form.
- **Code syncs of several MB (1.24).** They now stop for interrupts and remember
  where they were, as cleans on a worker already did. That's the likely reason for
  the 5 to 6%, and it's what lets the other cores get an answer in microseconds.
- **Cleaning memory on the ARMX6.** Half of core 0's 5% came with 1.20: the L2
  cache controller mustn't be given two jobs at once, so MWC checks that it's free
  first. The other half came with 1.24, and we don't know why yet. On a worker,
  1.24 was 4% slower for 8 MB and 10% for 4 KB in these runs, but only 1% for
  both in an earlier set (`results/b124/`) and in a later one (`results/b125/`), so
  1% is the likelier figure. A test build put this code back where it was in
  memory, and looked for unmapped pages only after a clean had failed. Neither
  made a difference worth having, so 1.24 has neither.
- **Cleaning 4 KB on core 0, Pi 4 (1.24).** 5% slower for memory in the slot. MWC now
  looks first whether core 0 has the pages mapped. (Three runs in `results/b124/`
  show 0.73 µs. They were made with an earlier build of 1.24, which asked RISC OS
  for the slot's size every time.)
- **SWIs sent to core 0, Pi 4 (1.24).** 3.5 to 3.8 µs in fourteen runs, against 3.0
  to 3.6 in six on 1.21. The added code takes only a few nanoseconds, so it's
  probably a matter of timing: whether the call arrives just before or just after
  core 0 goes to sleep. It's still faster than 1.18.
- **Making and ending a thread.** Most of it came with 1.21, on the ARMX6: MWC looks
  for a late memory error as a thread leaves a core and before the next starts, so
  that one program's error doesn't stop another's thread. `MWC_ThreadFree` also
  waits for the scheduler's lock since then.
- **Waking a worker on the ARMX6 (1.24).** Less than 0.1 µs, and probably for
  checking whose thread it is.

These reasons come from what changed in each version's code, checked by a second
reviewer. We haven't taken each change out again to prove it.

## Memory that grows (1.22)

Each time a program's slot grew, MWC touched every page in it, and RISC OS mapped
them all out again at the next `Wimp_Poll`. From 1.22 MWC reads the pages from the
kernel's list. The longest poll while a slot grew 4 MB at a time, with three threads
running:

| | 1.21 | 1.22, and so 1.24 |
|---|---|---|
| Pi 4, up to 66 MB | 248 to 279 ms | 17 to 33 ms |
| ARMX6, up to 66 MB | 2,408 ms | 215 ms |
| ARMX6, up to 198 MB | 7,009 ms | 280 ms |

A slot that shrank under running threads crashed 1.21 in 3 runs of 3 on the Pi 4.
On 1.24 it ran for 125 seconds on each machine with no wrong words.

**The threads needn't be running.** On 1.18 to 1.21, a program that has used MWC
threads can crash when it takes more memory and then gives it back, or gives some
back twice, even if every thread has ended. `tests/capture/slotback.c` shows it on
both machines: 1.21 crashes in both cases, and 1.24 passes. The benchmark itself did it
too. Its last step gives memory back, and it never got past that on 1.18 to 1.21 (16
runs of 16). Its figures are written before then.

**Still slow, and not MWC's:** RISC OS maps out what core 0 has touched, page by
page, at each poll. Keep that to about 32 MB. See
[the developer guide](DEVELOPER-GUIDE.md#12-memory-caches-and-generated-code).

## Earlier steps

Each was measured when it was made, with its own test, so these figures can't be
compared with the tables above.

| Version | What | Pi 4 | ARMX6 | Why |
|---|---|---|---|---|
| 1.09 | Threads stopped when RISC OS moves a page | 893 to 20 µs | 390 to 99 µs | Only the program that has the page is stopped, and at once, by a doorbell |
| 1.12 | Finding whose page it is | 94 to 60 µs | 463 to 245 µs | A quicker search of the page tables |
| 1.15 | Reading main memory, core 0 | | 139 to 393 MB/s | The L2 cache's prefetch is turned on; the HAL leaves it off |
| 1.18 | A higher-priority thread starting when every core is busy | 775 to 1.6 µs | 422 to 3.7 µs | A core is interrupted for it, instead of finishing its slice |
| 1.18 | Cleaning and invalidating 4 MB | | 19.3 to 11.2 ms | Both caches are done together in 64 KB pieces |
| 1.19 | Reading a file on a worker, 64 KB at a time, desktop idle | 12.5 to 18.1 MB/s | 18.6 to 34.9 MB/s | Core 0 stops resting between SWIs when no task needs it |
| 1.20 | Showing a 1920 x 1080 frame with EtnaRender 0.39 | | 11.7 to 4.3 ms | Every core's cache is cleaned whole, instead of the frame by address |

**The ARMX6's clock:** the figures here from 1.18 on are at 948 MHz, its speed while MWC
threads ran from 1.18 to 1.30. That's about 5% slower for calculation than 996 MHz. From the 1.35 beta
it's 852 MHz again, as it was before 1.18, so expect calculation to take about 11% longer than here. [The README](../README.md#the-armx6s-clock-cap) says why.

## 1.27 against 1.24

28 December 2026, one after the other: one run each. (The ARMX6 did two, and
the second replaced the first.) 1.27 changes what happens when a page move never
ends, and adds a few instructions to each move and each centisecond.

| | Pi 4, 1.24 | Pi 4, 1.27 | ARMX6, 1.24 | ARMX6, 1.27 |
|---|---|---|---|---|
| Three threads' work against one's | 3.0x | 3.0x | 3.0x | 3.0x |
| sysbench cpu, 4 threads (events a second) | 392 | 392 | 164 | 165 |
| sysbench threads, 4 threads (events a second) | 2,090 | 2,099 | 894 | 898 |
| sysbench memory, 4 threads (MiB a second) | 3,013 | 2,947 | 860 | 849 |
| 7-Zip compressing / decompressing (MIPS) | 4,205 / 6,120 | 4,168 / 6,120 | 1,662 / 2,321 | 1,663 / 2,322 |
| Make and end a thread (µs) | 5.64 | 5.58 | 6.76 | 6.74 |
| Futex there and back, two workers (µs) | 0.29 | 0.28 | 3.76 | 3.77 |
| SWI sent to core 0 (µs) | 3.86 | 3.88 | 6.76 | 6.65 |
| Suspend a running thread (µs) | 1.67 | 1.69 | 2.14 | 2.16 |
| Kill one thread while another is busy (µs) | 1.48 | 1.62 | 3.39 | 3.31 |
| Clean 4 KB, core 0, slot (µs) | 0.55 | 0.57 | 8.75 | 8.80 |

**The same,** within what two runs of one version differ by. Two short tests
on the Pi 4 were higher in this one run: a kill (1.62 µs, from 1.48), and waking
a worker after 1.3 s of rest (2.7 µs, from 1.5). Both are a mean of few, 1.27
didn't change that code, and the ARMX6 shows neither. They weren't run again.
How many times a second the desktop polls (26,913 on the Pi 4, from 61,142) varies
that much between runs of one version: 1.24 gave 30,514 and 52,392 before.

## 1.35 against 1.27

30 December 2026, one run each, against 1.27's of 28 December. They were made with 1.34, a test
build: 1.35's code for these machines is the same. **The ARMX6 ran at 852 MHz, its new
limit, and 1.27 at 948,** so anything that depends on the clock takes about 11% longer there.

| | Pi 4, 1.27 | Pi 4, 1.35 | ARMX6, 1.27 | ARMX6, 1.35 |
|---|---|---|---|---|
| Three threads' work against one's | 3.0x | 3.0x | 3.0x | 3.0x |
| One thread's work (ms) | 167 | 167 | 423 | 470 |
| sysbench cpu, 4 threads (events a second) | 392 | 392 | 165 | 151 |
| sysbench threads, 4 threads (events a second) | 2,099 | 2,079 | 898 | 817 |
| sysbench memory, 4 threads (MiB a second) | 2,947 | 2,943 | 849 | 776 |
| 7-Zip compressing / decompressing (MIPS) | 4,168 / 6,120 | 4,205 / 6,111 | 1,663 / 2,322 | 1,546 / 2,098 |
| Make and end a thread (µs) | 5.58 | 6.23 | 6.74 | 8.64 |
| Futex there and back, two workers (µs) | 0.28 | 0.29 | 3.77 | 4.61 |
| SWI sent to core 0 (µs) | 3.88 | 3.46 | 6.65 | 7.44 |
| Suspend a running thread (µs) | 1.69 | 1.66 | 2.16 | 2.51 |
| Kill one thread while another is busy (µs) | 1.62 | 1.76 | 3.31 | 3.69 |
| Clean 4 KB, core 0, slot (µs) | 0.57 | 0.55 | 8.80 | 9.78 |

- **Programs run at the same speed on the Pi 4.** On the ARMX6 they're 7 to 11% slower, from the clock.
- **Making and ending a thread takes longer:** about 0.7 µs on the Pi 4, and 1.9 on the ARMX6, of which
  the clock accounts for about 0.8. It only matters to a program that makes thousands of threads a second.
- **Several other short operations on the ARMX6 are slower by more than the clock:** the futex trip (22%), waking a
  worker after a rest (3.2 to 3.9 µs), suspending a thread (16%) and cleaning every core's L1 (37 to 44 µs). The longest
  L1 clean while a worker synced 8 MB of code was 910 µs, from 112. It's one run, and none of these has been looked into.
- **No supply dips** on the ARMX6 in these runs or the day's others since its start: 0 of 294,279 readings (`results/b135/armx6/bench/MWCVoltage.txt`).

**Moving memory is where 1.35 is quicker.** `tests/pagemap/GrowMove`, a program of 300 MB with three
threads, µs for each free page given out:

| | ARMX6, 1.30 (a test build, without the map) | ARMX6, 1.35 | Pi 4, 1.35 |
|---|---|---|---|
| The slot as it was | 2,163 | 19 | 83 |
| Just after it grew | 3,544 | 14 | 83 |
| After it shrank again | 2,158 | 19 | 83 |

In Strada on the Pi 4, with four tabs, the slowest click went from 20.9 s with 1.30 to 2.8 s, and changing
tabs from 11.0 s to 0.23 s. 1.27 has the same causes, but wasn't timed.

## Not measured

- FFmpeg, Lumen and Java on 1.24. (Strada and Reel run well on it: see the
  [change log](../CHANGELOG.md). Their speed hasn't been compared.)
- RISC OS on Linux: 1.24, 1.27 and 1.35 have only run in an emulator, where times mean little.
- **How long the longest `Wimp_Poll` takes** isn't in the tables. It was
  anywhere from 17 to 117 ms on the Pi 4 and 48 to 484 on the ARMX6, whichever
  the version, depending on what else the desktop had to do.

## Running it yourself

- **`tests/fixes124/mwcbench.c`** measures MWC itself. Build it with the
  riscos-crossdev GCC, then `mwcbench <results file>`. `mwcbench x <file>`, run
  twice at once, is the wake test.
- **sysbench and 7-Zip,** with `*Set UnixLib$MWC 1`:
  `sysbench cpu --threads=4 --time=5 run`, the same with `threads` and `memory`
  (`--memory-total-size=20G`), and `7zz b 2 -md22 -mmt4`.
- **To change version,** quit everything that uses MWC, then `*RMLoad` the other
  module. Check `*Help MWC` before you believe a figure.
- **The machines:** a Raspberry Pi 4 and an ARMX6 (at 948 MHz while MWC's threads
  run, 852 from 1.35), both at the desktop, with nothing else going on.
- **The logs** are in `results/progress/`, one folder a run (`p` Pi 4, `a` ARMX6).
  `python3 art/progress.py -v` prints every run, and makes the chart. Two are left
  out, 1.19's sysbench cpu and 1.24's 7-Zip in the first Pi 4 run: a command sent to the
  machine meanwhile cut their output short. 1.27's are in `results/b127/pi4/bench` and
  `results/b127/armx6/bench`, and 1.35's in `results/b135/pi4/bench` and `results/b135/armx6/bench`.
