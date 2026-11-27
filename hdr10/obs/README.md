# HDR10 capture: MK.2 → OBS (Rec. 2100 PQ, HEVC Main10)

Pieces:

- **Driver** (`hdr-10bit` branch, `build/sc0710.ko`): adds a `P010` format on the
  MK.2. 8-bit YUYV/BGR24 and the host tonemap are unchanged.
- **OBS** (`~/work/obs-hdr/install`, OBS 32.2.2 + `linux-v4l2` patch in
  `~/work/obs-hdr/src`, branch `hdr-v4l2`): reads P010 and tags PQ sources as
  Rec. 2100 PQ. Runs portable, so its settings live in
  `~/work/obs-hdr/install/config`, apart from the system OBS. No websocket or
  browser source in this build.

Record HDR:

1. Close the system OBS.
2. `sc0710-switch.sh p010` (loads the P010 driver; asks for sudo).
3. `obs-hdr.sh` (profile/scene collection "HDR": P010, Rec. 2100 PQ, NVENC
   HEVC 10-bit CQP 18, hybrid MP4 into `~/work/obs-hdr/recordings`).
   Re-create that config from the system one with `setup-hdr-config.sh`.
4. Back to normal: close the HDR OBS, `sc0710-switch.sh stock`, start `obs`.

The P010 driver also serves the system OBS's YUYV as before, so step 4's
switch back is optional. Don't run both OBS at once: the card has one
capture format at a time.
