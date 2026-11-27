# alancnet/sc0710: experimental branches

Fork of [Nakildias/sc0710](https://github.com/Nakildias/sc0710) with
**experimental** changes for the Elgato 4K60 Pro MK.2. Not reviewed or
released upstream. Tested only on an Elgato 4K60 Pro MK.2 capture card, KDE Plasma on Wayland and an NVIDIA RTX 3080. Other hardware is untested.

| Branch | What it is |
|---|---|
| `culvert-perf` | Faster host HDR-to-SDR tonemap: lookup tables for YUYV luma and chroma, and the tonemap split across several CPU cores. |
| `hdr-10bit` | Built on `culvert-perf`. Adds a `P010` (10-bit 4:2:0) capture format on the MK.2 for HDR10 passthrough, plus `hdr10/`: notes on how the card's 10-bit modes are selected (register level, in our own words), a frame decoder, experiment scripts and an OBS launcher. |

No Elgato driver files, decompiled code or capture recordings are included.
For HDR recording in OBS see branch `hdr-v4l2` or `culvert-combined` in
[alancnet/obs-studio](https://github.com/alancnet/obs-studio).
