# Reel mwc4 (FFmpeg r151) on the Pi 4, 2026-12-01 evening

Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

- **Build:** `FFmpeg/dist/r151/Reel-0.1.32-mwc4.zip` (md5 f7d0138a…, checked), installed at `SDFS::ePic.$.Test.MWC.R151`.
- **MWC:** 0.05 (worker build 13).
- **Clips:** in `results/clips4/` (md5s in `MD5SUMS`), 10 s each, with no sound.
  - `hevc10_2160p60`: a stream copy of the Jellyfin 4K HEVC 10-bit 60p 40 Mbit/s test file.
  - `hevc_2160p30` and `hevc_1080p30`: x265 ultrafast, 8-bit.
  - `h264_1080p30`: x264 High.
  - `h264_1080i25`: x264 High, interlaced (tff).
- **Method:** one Obey file per run sets `Reel$Log`, with or without `Reel$NoMWC`. Figures are from Reel's log, summed by `reel-mwc4/sum.py`. The logs and Obey files are in `reel-mwc4/`. The window was Reel's default (1440x810 on the 1920x1200 desktop), and the overlay was on unless stated.

## Results
| Clip | With MWC | `Reel$NoMWC` |
|---|---|---|
| HEVC 4K 10-bit 60p (block, overlay halved to 1080) | 10.3 shown a second, 12 late, 6 skip spells | 7.8 a second, 5 late, 5 skip spells |
| HEVC 4K 8-bit 30p (block, overlay halved) | 10.4–11.4 a second, 35–39 late, 12 skip spells | 10.3 a second, 52 late, 17 skip spells |
| HEVC 1080p30 (block, overlay 1:1) | 27–28 a second over the run (30 once going); 4–9 late, all in the last second; core 0 asleep 71–72%; convert on core 0 2.6–2.8 ms | 28 a second, 0 late, asleep 72%; convert 7.4 ms (all 281 on core 0) |
| H.264 1080p30, no overlay (decoded on the ARM*) | 30 a second, 0 late, asleep 77–80% (4 threads) | 25.6 a second, **33 late skips, deblocking turned off**, asleep 0% |
| H.264 1080p30, overlay (ARM*) | 30 a second, 0 late, asleep 96–99% | not run |
| H.264 1080i25, Deinterlace Auto (yadif), overlay | **25 a second, 0 late**, asleep 72%, deinterlace 7.8 ms | 21.2 a second, **24 late skips**, asleep 0%, deinterlace 13.7 ms |

\* The VideoCore wasn't used: the log has no VideoCore line, and Reel fell back to the ARM silently (probably gpu_mem below 128 on this Pi). So mwc2's "H.264 on the VideoCore without the overlay" case wasn't covered.

- **Seek, pause and frame step** (HEVC 1080p, MWC): pause, play, `.` and `,` steps, and a seek back 10 s all worked. There was 1 more late picture after the seek, then it played to the end.
- **Picture checks** (the cache question): two 4K pictures drawn from worker-converted frames looked clean. With Media info over the window, the overlay is hidden and Reel draws the picture, and Media info said "17–18 from the HEVC block converted on the worker cores" that second. So did the paused 1080p picture. Screen grabs can't see the overlay itself.

## 4K HEVC is slow, with or without MWC
- **The figures:** about 10 pictures a second of 30 (or 60). It's the same with:
  - `Reel$NoMWC`;
  - **MWC unloaded** (11.3 a second, 58 late);
  - **the installed `Apps.Video.!Reel`** (built 15:39 today, hevcdec 0.1.16): 10.2 a second, 57 late.

  So it isn't mwc4's converter or MWC.
- **Media info** (MWC, 4K 8-bit): the block decoded 21.4 a second at 18 ms each (1.84× real time), but only 15.5 were shown.
- **The log, each second:**
  - 600–1100 ms "giving it packets";
  - 2000–6000 "pictures left a moment (not done when due)";
  - with 4K 10-bit, gaps of 1–2.5 s with no pictures, then "N s behind with nothing in hand: the clock moved back".
- **Earlier claim:** Reel 0.1.24 (October) was said to play 4K 8- and 10-bit at 40 Mbit/s smoothly, so this may be a regression on the FFmpeg/ReelHWAccel side.

## Service_PagesUnsafe from the HEVC block path
- **Counts** (MWC's own counter, `*MWCInfo` "pages moved: unsafe"; one per service call):

  | Activity | Calls |
  |---|---|
  | Idle, 10 s | 0 |
  | H.264 1080p, 10 s | 0 |
  | HEVC 1080p, 10 s (with `Reel$NoMWC` too) | 15,000–17,000 (about 1,500 a second) |
  | HEVC 4K 8-bit, 10 s | about 74,000 (about 5,700 a second) |

- **Why it matters:** each pair makes MWC hold and park every worker (`s_unsafe`: SC_HOLD, `wait_idle`). With MWC, that stalls the converter and any other worker thread thousands of times a second. Even without MWC, it's that many kernel page moves.
- **Where it comes from:** something in hevcdec's per-picture path is moving physical pages, perhaps a contiguous or specific-page claim, or a PMP page change. Reported to FFmpeg and ReelHWAccel.
- **On our side:** an option for later is to skip the park when no worker thread could touch the moved pages. That needs care; not done.
