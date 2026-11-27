#!/bin/bash
# obs-rec.sh SECONDS : record with the HDR OBS for SECONDS, sample CPU mid-way, stop cleanly
source $HOME/work/hdr-10bit/exp/lib.sh
secs=${1:-30}
resume "HDR OBS test recording ${secs}s"
log "HDR OBS record ${secs}s"
cd ~
env WAYLAND_DISPLAY=wayland-0 XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus \
  setsid -f $H/sc0710/hdr10/obs/obs-hdr.sh --startrecording >/tmp/obs-hdr.out 2>&1 </dev/null
sleep 3
P=$(pgrep -x obs | head -1); log "obs pid $P"
sleep $((secs / 2))
python3 -I $H/exp/cpu.py 10 | tee -a $LOG
sleep $((secs / 2 - 10))
kill -TERM $P; for i in $(seq 1 30); do kill -0 $P 2>/dev/null || break; sleep 1; done
kill -0 $P 2>/dev/null && log "obs still running" || log "obs exited"
L=$(ls -t $HOME/work/obs-hdr/install/config/obs-studio/logs/*.txt | head -1)
grep -E "frames output|drawn frames|lagged frames|skipped frames|Stopped capture" "$L" | tee -a $LOG
