# MK.2 10-bit capture: notes

Branch `hdr-10bit` (worktree `~/work/hdr-10bit/sc0710`, based on 60753c5, the
installed DKMS commit). `~/work/hdr-10bit/NOTES.md` is a symlink to this file.

## 1. Sources

| What | Where | SHA-256 |
|---|---|---|
| **MK.2 Windows driver 1.1.0.195** (2021-09-30), INF `GameCapture4K60ProMK2.inf`, HW ID `PCI\VEN_12AB&DEV_0710&SUBSYS_000E1CFA` | Microsoft Update Catalog, update id `49a13b4a-ffa7-4a35-845a-6ec413643258`, cab `catalog.s.download.windowsupdate.com/c/msdownload/update/driver/drvs/2021/11/driverpackage_729785afb05c725ecd147d0b3c9d2071e6b038cc.cab` | cab 78b9eb26…, SYS 88490b81… |
| 4K Pro driver 1.1.0.202 (catalog copy, `PP.SC0710.X64.SYS`) | catalog update `b84c1312-…` | cab 78325faf…, SYS 6e5b70f5… |
| 4K Pro driver 1.1.0.202 (Elgato installer, used in the feasibility study) | local copy, not published | — |

The catalog search `VEN_12AB&DEV_0710&SUBSYS_000E1CFA` lists 1.1.0.185, .189 and
.195 for the MK.2; .195 is the newest there. Elgato's site (newer MK.2 builds, if
any) still 403s to curl.

Static analysis with Ghidra 12.2 (headless). Neither the Windows drivers nor any
decompiled or disassembled code is included in this repository; the notes
below describe the findings in our own words.

## 2. How Windows switches the MK.2 into 10-bit (static analysis, MK.2 build 195)

### 2.1 Who decides "10-bit"

Stream start (`FUN_1402584ec`, also the D0-power and firmware-reset paths) turns 10-bit on when
`ColorDeep` is 1 (10-bit), or when it is 2 (auto) and the client negotiated
P010 or P210.

- `ColorDeep` = `CustomAnalogVideoNativeColorDeepProperty` (dev+0x8540). INF
  default **2 = AUTO**.
- `out_is_p010_or_p210` (dev+0x8544) is set in the DirectShow format negotiation
  when the client picks fourcc `P010` or `P210`.
- So on Windows: the app asks for P010 → driver programs 10-bit. That fits the
  OBS forum report that the MK.2 offers P010 in OBS.

When `ten_bit`, the 4:4:4 selector is forced to 0. Then
`FUN_14026393c` = **`SC0710_HwStartVideoDMA`** programs the pipeline.

### 2.2 `SC0710_HwStartVideoDMA` (MK.2 build)

Mode selection (`m`, printed as `mode = %d` in its DbgPrint):

| m | When (MK.2, `ten_bit`) | Wire layout (per pair of picture rows) | Bytes/frame | C8 |
|---|---|---|---|---|
| 0 | 8-bit (today) | YUYV rows | w·h·2 | h |
| 1 | `ten_bit`, w·h·fps ≤ 265 420 800 (1080p60, 1440p60, 4K30) | **Y row, Y row, CbCr row, 16-bit samples** (= P010, line-interleaved) | **w·h·3** | **h·3/2** |
| 2 | `ten_bit`, w·h·fps > 265 420 800 (**4K60**) | **Y row, Y row, CbCr row, packed 10-bit** (4 samples / 5 bytes, LSB first) | **w·h·15/8** | **h·3/2** |
| 3 | forced when PCIe gen < 3 **and** width < 3 and w·h·fps > 276 480 000 (not us: Gen2 x4) | NV12-style 8-bit, same row interleave | w·h·3/2 | h·3/2 |

Register writes in order (BAR0, `dev+0x108` is BAR0):

```
C8 = h (m=0)  |  h*3/2 (m=1,2,3)
D0 = fmt                                    // see below
CC = (CC & ~0x800) | (m==3 && fps>60 ? 0x800 : 0)
DC = dev_state+0x260                        // Linux writes 0
D0 = fmt | 0x200                            // unlock pulse
D0 = fmt
... XDMA engines started ...
D0 |= 1  (GO, FUN_1402638b4)
```

D0 `fmt` value:

```
fmt  = (flag_9be4 ? 0x800 : 0)
fmt |= 0x10 if (MCU fw < 190823 && w*h*fps < 150 000 001) || (MCU fw >= 190823 && state+0x264 == 1)
m=0: 0x4000 | (444==1 ? 0x40 : 444>=2 ? 0x60 : 0)
m=1: 0x0820          (4K Pro build 202: 0x0020)
m=2: 0x0420
m=3: 0x4020
fmt |= 0x100
```

So, for the MK.2 with the Linux driver's existing bits (it uses 0x4100 for YUYV,
i.e. no 0x10, no 0x800):

| Format | D0 (idle) | D0 pulse | C8 at 1080p | C8 at 2160p | frame bytes 1080p | 2160p |
|---|---|---|---|---|---|---|
| YUYV (today) | 0x4100 | 0x4300 | 0x438 | 0x870 | 4 147 200 | 16 588 800 |
| **10-bit m=1** | **0x0920** (alt 0x0120) | 0x0B20 | 0x654 | — | 6 220 800 | — |
| **10-bit m=2** | **0x0520** | 0x0720 | — | **0xCA8** | — | **15 552 000** |

Field reading of D0 bits 5..14: 0x4000 = 8-bit, 0x0400 = packed 10-bit,
0x0800 (with 0x20) = 16-bit containers, 0x20 = 4:2:0 row-interleaved, 0x40 = 4:4:4.

### 2.3 Host side (frame routine `FUN_14025b700`)

- Output P010, m=1: two strided copies per row pair (2 luma rows, then 1 chroma
  row at +4w bytes), source step 6w bytes. Plain copy, no bit shuffling.
- Output P010, m=2: unpack loop, source line length `w*5/4` bytes, three source
  lines per row pair. Per 5-byte group:
  `s0 = u16@0 << 6`, `s1 = (u16@1 & 0xfffc) << 4`, `s2 = (u16@2 & 0xfff0) << 2`,
  `s3 = u16@3 & 0xffc0` (i.e. 10-bit LSB-first samples, MSB-aligned into 16 bits).
- Output NV12/YV12 from m=2: only placeholder debug prints, i.e. in build 195 10-bit input only converts to
  P010 (and P210?), not to 8-bit formats. The 4K Pro build 202 has more paths.
- Mode is read back per frame from state+0x130 (=m) and +0x12c (=444).

### 2.4 MCU (I2C) side

- For the MK.2 subsystem (0x000e), `SC0710_HwStartVideoDMA` does **no** MCU
  writes; the MCU 0x31/0x32 control-byte block there only runs for other boards
  (subsystem 1/2/4/8/0x401/… and 0x11).
- The Linux driver already sets MCU 0x32 sub 0 bit 0x40 ("10-bit prefer") and
  the Switch 2 is sending HDR-PQ; HDMI-side deep color is a separate question
  from the FPGA packer and does not gate the D0 mode.
- Version gates: state+0x225c = MCU firmware date (I2C 0x55 cmd 0x58, YYMMDD
  decimal), state+0x2268 = FPGA version (BAR0 0x08, hex date).

### 2.5 Differences 4K Pro 202 vs MK.2 195

- m=1 D0: 0x0020 (202) vs 0x0820 (195). The 0x800 bit in 195 is also ORed in
  globally when flag 0x9be4 is set; 202 dropped that flag.
- 202 adds 12ab:0750 sizing, PCIe width<2 forcing of m=3, and more board cases.
- The m=2 wire format and unpack are the same.

## 3. Mapping onto the Linux driver

- `lib/sc0710-dma-channels.c: sc0710_program_pipeline_regs()` writes C8, D0,
  CC=0, DC=0, **D0=0x4300 (hard-coded pulse)**, D0. For 10-bit the pulse must
  be `d0 | 0x200`, and C8 must be `h*3/2`.
- `sc0710_pixfmts[]` (`lib/sc0710-video.c:320`) only has integer `bpp`;
  `sc0710_framesize()` (`lib/sc0710.h:757`) and the dynamic-format
  `framesize` (`lib/sc0710-i2c.c:1097`) are `w*bpp*h`. 10-bit needs a wire size
  (w·h·3 or w·h·15/8) separate from the V4L2 `sizeimage` (P010: w·h·3).
- Tonemap, tear detector and weave must skip the new layout.

## 4. Ranked candidate writes (for the live phase)

1. **4K60 source → m=2**: C8=0xCA8, D0=0x0520 (pulse 0x0720), DMA frame
   15 552 000 bytes. Highest confidence: identical in both builds.
2. **1080p60 source → m=1**: C8=0x654, D0=0x0920 (pulse 0x0B20), DMA frame
   6 220 800 bytes. Needs the Switch at 1080p (not changing its settings), so
   only if it happens to output 1080p.
3. m=1 alternative D0=0x0120 (4K Pro 202 value) if 0x0920 misbehaves.
4. m=2 / m=1 with 0x10 added (low-rate / MCU-version bit), if the picture is
   shifted or the frame size is off.

Success signature: DMA completes frames at the new size; luma rows decode to
10-bit values whose low 2 bits are not all zero (real 10-bit) and whose top 8
bits match the 8-bit YUYV capture of the same scene; HDR PQ code values (e.g.
SDR-white UI around 10-bit 500-600).

## 5. Live results (2026-11-27, Switch 2 at 3840x2160p60 HDR10)

**Found: the switch is BAR0 0xD0 (format) + 0xC8 (line count), exactly as in
the Windows MK.2 driver. No new MCU writes are needed.** The branch adds a
load-time `tenbit` module parameter (commit fe93c15) that programs it.

Exact writes (stream start, replacing the YUYV values; GO = D0|1 afterwards as
before):

| Mode | C8 | D0 | D0 pulse | CC | DC | DMA bytes/frame at 2160p |
|---|---|---|---|---|---|---|
| m=2 packed 10-bit 4:2:0 (Windows uses it at 4K60) | 0x0CA8 (h·3/2) | **0x0520** | 0x0720 | 0 | 0 | 15 552 000 (933 MB/s) |
| m=1 16-bit 4:2:0 (Windows: ≤ 4K30 / 1440p60 / 1080p60) | 0x0CA8 | **0x0920** | 0x0B20 | 0 | 0 | 24 883 200 (1.49 GB/s) |
| (old) YUYV 8-bit | 0x0870 | 0x4100 | 0x4300 | 0 | 0 | 16 588 800 |

Register values read before the first write (driver printk):
`C8 0x870, D0 0x4100, CC 0, DC 0x1050`.

| Exp | Setup | Result |
|---|---|---|
| ref | culvert-perf module, sw_tonemap=0, YUYV | 8-bit: 159 Y levels, low 2 bits always 0 |
| 1 | `tenbit=1` → m=2, D0=0x0520 | 4 frames × 15 552 000 B, no errors. Y 647 levels, low 2 bits 25/25/25/25 %, correct picture and chroma alignment |
| 2 | `tenbit=2` (force m=1 at 4K60), D0=0x0920, BGR3 buffers | 4 × 24 883 200 B. Words MSB-aligned (low 6 bits 0 = P010), Y 677 levels, correct picture |
| 3 | m=1 + device sysfs `color_deep=0` (MCU 8-bit prefer) | still 10-bit (701 levels). Expected: HDMI 2.0 4K60 HDR is YCbCr 4:2:2, a 12-bit container independent of deep-color mode, so this control cannot discriminate at 4K60 |

Wire layouts confirmed: per pair of picture rows, three DMA rows
`Y(row 2k), Y(row 2k+1), CbCr(interleaved, Cb first)`; m=2 rows are w·5/4 bytes
of 10-bit samples packed 4-in-5 bytes LSB first; m=1 rows are w·2 bytes of
16-bit LE samples MSB-aligned. Decoder: `hdr10/tools/decode.py`. No hangs, no
DMA errors; the driver was restored to the culvert-perf DKMS module (same
srcversion and parameters) and OBS restarted.

## 6. Phase 2: P010 format + OBS (done 2026-11-27)

The experimental `tenbit` parameter is gone; the driver now offers
`V4L2_PIX_FMT_P010` on the MK.2 (commits 5e91749, b7bbce2):

- Mode by pixel rate as Windows does (`sc0710_p010_packed`): packed above
  265 420 800 px/s, else 16-bit. C8 = h·3/2, D0 0x0520 / 0x0920, pulse d0|0x200.
- DMA thread gathers the wire frame into `frame_staging_buf`, then
  `sc0710_p010_convert()` unpacks / de-interleaves into `weave_staging_buf`
  on the culvert-perf stripe workers (`sc0710_run_striped`, generalized from
  the tonemap), then the usual copy to clients. Bit-exact against
  `tools/decode.py` on the Phase 1 dumps (both modes).
- P010: never tonemapped (hw or sw), no BGR24 auto-pick, no zero-copy, no
  tear check/weave. S_FMT to/from P010 settles the HDR pipe immediately.
- Colorimetry from the source: BT.2020 / SMPTE 2084 / BT.2020 / limited.
- 4K Pro and Cam Link Pro don't list P010.

Measured at 3840x2160p60 HDR10 (Switch 2), `exp/perf.sh` + `exp/cpu.py`:

| Format | Delivered fps | sc0710 dma thread | stripe kworkers (sum) | whole system |
|---|---|---|---|---|
| P010 | 60.00 | 43–52 % | 73–82 % (7–11 threads, ~8 % each) | 1.24–1.3 cores of 12 |
| YUYV + sw tonemap (unchanged) | 60.01 | 45 % | 104 % | 1.5 cores |
| HDR OBS recording (P010, NVENC) | 60 (3745 frames / 60 s) | 52 % | 73 % | 1.9 cores (+OBS graphics 29 %, v4l2 capture 15 %) |

OBS (`~/work/obs-hdr/src` branch `hdr-v4l2`, commit 2124e76): linux-v4l2 maps
P010 and tags SMPTE 2084 sources Rec. 2100 PQ (`frame->trc = PQ`). Built
side by side (portable, `~/work/obs-hdr/install`), launcher and config in
`hdr10/obs/` (see its README). 60 s recording, ffprobe:
`hevc Main 10, yuv420p10le, bt2020nc / smpte2084 / bt2020, 60/1, tv range`,
mastering display (BT.2020 primaries, D65, 0–1000 nits) and CLL 1000/1000
(from the profile's HDR nominal peak, not the source's InfoFrame). OBS
reported 5 of 3718 frames lagged (0.1 %, at start-up).

Not tested live: mode 1 through the new P010 path at 1080p/1440p (the Switch
stayed at 4K60); mode 1 itself was verified raw at 4K60 in Phase 1 and the
converter is bit-exact on that dump.

## 7. Next

- Optional: convert straight from the DMA chain buffers to skip the gather
  copy (~15 MB/frame); expose the packed wire as a vendor fourcc.
- HDR10 metadata from the source's DRM InfoFrame (V4L2 HDR10 controls).
- Upstream: driver PR to Nakildias/sc0710, linux-v4l2 PR to obs-studio.

## 8. Log

- 2026-11-26/27: MK.2 driver fetched from the Microsoft Update Catalog; Ghidra
  installed (pacman, new packages only; rizin removed again because the
  partial `-Sy` left it linked against a newer libcrypto). Static analysis
  above. No card access, no module loads.
- 2026-11-27 00:05–00:08: live session (go-ahead given). OBS closed, 8-bit
  reference, PipeWire stack stopped (it holds the card's ALSA device), test
  module loaded with tenbit=1, then tenbit=2, color_deep control; restored
  DKMS module, PipeWire, OBS (native Wayland). Full log `hdr10/exp/exp.log`,
  raw dumps in `~/work/hdr-10bit/caps/` (not committed, ~500 MB).
