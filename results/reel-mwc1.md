# Reel / ReelEGL mwc1 (FFmpeg r148, UnixLib rc9) on MWC 0.05: playing on the worker cores (2026-12-01)

Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE).

## Setup
- **Machine:** Pi 4, stock 5.31 ROM, MWC 0.05 (build 13), !Cores open.
- **Install:** Reel and ReelEGL from `FFmpeg/dist/r148/Reel-0.1.32-mwc1.zip`, at `SDFS::ePic.$.Test.MWC.R148` (the owner's installed Reel is untouched).
- **Clips:** r147's 10 s 1080p30 clips. Reel was started with the clip (`play-*` Obey files).
- **Compared:** with MWC (the default) and with `Reel$NoMWC` set. Each figure is from Reel's own log, once a second; the logs are in `reel-mwc1/`.

| Clip (Reel) | Without MWC | With MWC (decode threads) |
|---|---|---|
| AV1 1080p30 | 14–30 pictures a second, asleep 0–7%, decode 29–46 ms a picture; **20 late, a skip spell, 9 late skips**; 10 s of video took 15.7 s | **30 a second, 0 late**, asleep 75–87% (3 dav1d threads) |
| VP9 1080p30 | 30 a second, asleep 16–31% (decode 21–24 ms on core 0) | **30 a second, 0 late, asleep 90–99%** (4 threads) |
| H.264 High 10 1080p30 (the VideoCore won't take it) | 19–23 a second, asleep 0%, decode 34–45 ms; **67 late skips** | **30 a second**, 3 late at the start, asleep 38–92% (4 threads) |
| AV1 1080p30 in **ReelEGL** | not run | **30 a second, 0 late**, asleep 75–86% |

- **Controls:** a seek back of 10 s, pause, frame steps (`.` `,`) and play on High 10 with MWC all worked: 0 late, and the picture showed after the seek.
- **Names:** !Cores showed the threads by name, "dav1d-worker" on the cores (UnixLib rc9 → MWC level 3).
- **Core 0:** during AV1 playback Reel used about 28–37% of core 0 (convert and draw), with the workers at about 50% each.
- **Not tested:** sound (these clips have none), YouTube or the network reader, and the hardware paths. Those paths keep `thread_count` 1, so they're unchanged.
