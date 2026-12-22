# Reel mwc6 (FFmpeg r153) on the Pi 4, 2026-12-01 20:30

Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

- **Build:** `FFmpeg/dist/r153/Reel-0.1.32-mwc6.zip` (md5 87eb2d7b…, checked), installed at `SDFS::ePic.$.Test.MWC.R153`.
- **MWC:** 0.05.
- **Clips and method:** as for mwc4 and mwc5. Logs, Obey files and two !Cores screenshots are in `reel-mwc6/`.
- **!Cores** was open on the desktop (left by the owner), behind Reel's window.

## Results
| Clip | mwc6, MWC | mwc6, NoMWC | mwc5, MWC |
|---|---|---|---|
| Jellyfin 4K 10-bit 60p | **12–42 a second, uneven** (19 on average); 2 late, 4 skip spells | **60 a second** (58–61), 7 late, all in the first second | 12–42 |
| 4K 8-bit 30p | 30 a second (one second dipped to 16, 3 late); core 0 asleep 67–81%, convert 3–4 ms | not rerun (mwc5: 30) | 30 |
| HEVC 1080p30 | 30 a second, 2 late in the first second, asleep 76–93% | not rerun | 30 |
| PagesUnsafe a run | 1080p 9,658; 4K 8-bit 37,171; 4K 10-bit 44,940 (NoMWC) | | the same |

## 4K 10-bit 60p with MWC: the three converters are mostly idle
- **!Cores during playback** (`cores-threads-4k60.png`, `cores-tasks-4k60.png`):
  - Reel has its 3 converter threads, on cores 1 and 2, both "waiting".
  - Reel uses **92% of core 0** but only **37% across the workers** (1.8 s of worker time against 9.9 s on core 0).
- **`*MWCInfo` across 4 s of playback:**
  - only 39 futex sleeps and 39 wakes in all;
  - each worker ran a thread for about 150 timer ticks (1 ms each), so about 4% busy.
- **Reel's log, each second:**
  - "0 pictures waiting" nearly every second;
  - core 0 converted 7–15 pictures itself "with it busy" at 25–45 ms each;
  - "conversions waited" 12–54 times (25–124 cs);
  - in the slow seconds, draw 40–46 ms with no overlay buffers replaced.
- **Without MWC:** core 0 converts every picture with the block idle at 18 ms, copies at 18 ms, and keeps 60.
- **Reading:** the converters are starved. The picture queue never gets ahead, because core 0 is the bottleneck. So most pictures fall due unconverted, and core 0 converts them while the block is busy, which is slower. The extra threads change nothing because they're given nothing to do.
- **The MWC side looks fine:** few sleeps and wakes, and no long waits on the workers. That's consistent with the workers not being given jobs.
- **Seek and step:** not repeated (fine in mwc5).
