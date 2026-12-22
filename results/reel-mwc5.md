# Reel mwc5 (FFmpeg r152) on the Pi 4, 2026-12-01 20:00

Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

- **Build:** `FFmpeg/dist/r152/Reel-0.1.32-mwc5.zip` (md5 4cf6b45a…, checked), installed at `SDFS::ePic.$.Test.MWC.R152`.
- **MWC:** 0.05.
- **Clips and method:** as for mwc4 (`reel-mwc4.md`). The logs and Obey files are in `reel-mwc5/`.
- **PagesUnsafe:** `run.sh` takes `*MWCInfo` before and after each run. That's MWC's count of Service_PagesUnsafe calls.

## Service_PagesUnsafe
| Run (about 25 s, Reel started to quit) | mwc5, MWC | mwc5, NoMWC | mwc4 |
|---|---|---|---|
| HEVC 1080p30 | 9,658 | 10,407 | 15,000–17,000 |
| HEVC 4K 8-bit 30p | 37,208 | 40,228 | about 74,000 |
| HEVC 4K 10-bit 60p | 40,886 | 44,940 | not counted |

- **Where they fall** (4K 8-bit, sampled during one run):
  - about 27,400 in the first 2 s;
  - 9,500 in the next 2 s (playback starts at 3.3 s);
  - then **120 in 3 s, and 0 in the 3 s after**;
  - about 190 at quit.
- **So steady playback is now near 0.** What's left is opening: the frames and buffers being claimed. Opening takes 2.3–3.1 s, with 2.3–3.0 s "giving it packets" before the first picture.

## Pictures a second (after the first second)
| Clip | mwc5, MWC | mwc5, NoMWC | mwc4 |
|---|---|---|---|
| HEVC 4K 8-bit 30p | **30**, core 0 asleep 81–90%, core-0 convert 1.9 ms | **30**, asleep 41–58%, convert 13.8 ms | about 10 |
| HEVC 4K 10-bit 60p (Jellyfin) | **12–42, uneven**: core 0 converts most pictures itself (8–16 a second "with it busy", 29–45 ms each, conversions waiting), asleep 0–12% | **60**, 5 late (all in the first second), asleep 0–16%; core 0 converts every picture with the block idle, 18 ms each | about 8–10 |
| HEVC 1080p30 | 30, 1 late (at the start; **the end-of-clip lates are gone**), asleep 90% | 30, 0 late, asleep 70% | 30 |

- **4K 10-bit 60p with MWC is worse than without.** At 60 a second the one converter thread doesn't keep ahead: a halved 10-bit picture takes about 18 ms on core 0, against 16.7 ms between pictures. So pictures fall due before the worker has them, and core 0 converts them itself while the block is busy, at 30–45 ms each.
- **Possible fixes, for FFmpeg:**
  - more than one converter thread (there are three workers);
  - or don't hand pictures to the converter when it's behind.
- **Seek, pause and frame step on 4K** (MWC) were fine: 30 a second again within a second of the seek. The paused pictures were clean (`mwc-350a/b`).
