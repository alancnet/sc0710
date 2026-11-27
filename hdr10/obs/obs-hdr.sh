#!/bin/bash
# Launch the side-by-side HDR OBS (OBS 32.2.2 + linux-v4l2 P010/PQ patch).
# Portable mode: its config lives in ~/work/obs-hdr/install/config, separate
# from the system OBS (~/.config/obs-studio). Needs the sc0710 build with
# P010 loaded (see hdr10/obs/README.md). Don't run it alongside the system
# OBS: both would open the capture card, which has one format at a time.
D=$HOME/work/obs-hdr/install
cd "$D/bin" || exit 1
export LD_LIBRARY_PATH=$D/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
exec ./obs --portable "$@"
