# FFmpeg r147 (UnixLib 5.0.3.13-rc8) on MWC 0.04: software codecs on the worker cores (2026-12-01)

Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

## Setup
- **Machine:** Pi 4, stock 5.31 ROM, MWC 0.04 worker build 10. Driven through TestAgent.
- **The build:** FFmpeg's `dist/r147/ffmpeg,ff8` (md5 3250a5c9…), with their 10 s 1080p30 / 720p30 clips.
- **How each run went:** in a TaskWindow, so the desktop and !Cores kept running. `UnixLib$MWC` was unset ("off": every thread on core 0) or 1 ("on": every thread but the main one on cores 1–3).
- **Measure:** `-benchmark` rtime, which is wall time, for 150 frames (90 for x264). The outputs are in `ffmpeg-r147/`.

| Workload | Core 0, 1 thread | Core 0, 4 threads | MWC, 2 | MWC, 3 | MWC, 4 | Best speed-up |
|---|---|---|---|---|---|---|
| AV1 1080p30 decode (dav1d) | 6.41 s (23 fps) | 6.85 s | 3.39 s (44 fps) | **2.71 s (56 fps)** | 2.75 s (55 fps) | **2.37×** |
| VP9 1080p30 decode, frame threads | 3.90 s (39 fps) | 4.15 s | 2.27 s | 1.84 s | **1.79 s (84 fps)** | **2.17×** |
| VP9 1080p30 decode, slice threads | | 4.28 s | | | 1.93 s (79 fps) | 2.02× (vs 1 thread) |
| H.264 High 10 1080p30 decode | 7.70 s (19 fps) | 8.02 s | | | **3.24 s (47 fps)** | **2.38×** |
| x264 veryfast 720p encode (from H.264 720p) | 8.72 s (10 fps) | 8.96 s | 3.62 s | 3.40 s | **3.35 s (27 fps)** | **2.60×** |

## What it shows
- **Real time:**
  - AV1 and VP9 1080p30 now decode faster than real time on the ARM: 56 and 84 fps, against 23 and 39 on one core.
  - The 10-bit H.264 that the VideoCore won't take reaches 47 fps.
- **Threads on core 0 alone:** 4 threads on core 0 are 3–7% *slower* than 1, from switching cost. That's the old single-core RISC OS picture.
- **Scaling:**
  - 3 threads is where it stops, since there are 3 workers; the main thread is on core 0 as well.
  - x264 beats 2.5×: its main thread decodes the H.264 source on core 0 while 2–3 workers encode.
- **Correctness:** the decoded pictures are identical with and without MWC (`-f md5`):

  | Codec | MD5 |
  |---|---|
  | AV1 | d5a6d040… |
  | VP9 | ac5e6208… |
  | High 10 | 3ce0ac40… |

- **MWC's own cost is small.** In the x264 run with 4 threads (3.35 s), 13 threads were made, 96 SWIs went to core 0 (heap growth and similar), and there were 2,183 futex sleeps (about 650 a second). The rest is compute.
- **Bug found and fixed:** the first AV1 run froze with a thread left in the run queue while all three cores were idle. See README, "Scheduler fix" (worker build 10). After the fix every run completed, and the regressions pass.
- **Not MWC, seen twice in about 40 runs:** UnixLib's "Cannot open @ for I/O redirection" at start-up. The `2>o-…` file name was read as "@". It happened once with `UnixLib$MWC` unset, before any thread existed. It's reported to UnixLib.

## Still to do
- Profile where the remaining time goes: UnixLib's big lock around malloc, and the 1-in-4 time with a core idle in VP9.
- Try `-threads 3` against `-threads 4` per codec, and the FFmpeg `ffplay`/Reel path.
