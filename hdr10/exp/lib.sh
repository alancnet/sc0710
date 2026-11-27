# Shared helpers for the hdr-10bit live experiments. Source me.
# Every step: append to LOG, write RESUME (what is about to happen), sync.
H=$HOME/work/hdr-10bit
LOG=$H/exp.log
RESUME=$H/RESUME.md
CAPS=$H/caps
KO=$H/sc0710/build/sc0710.ko
GOOD_KO=$H/state/sc0710-culvert-perf.ko.zst
log() { echo "$(date '+%F %T') $*" | tee -a "$LOG"; sync; }
resume() {
  cat > "$RESUME" <<R
# hdr-10bit resume note ($(date '+%F %T'))
About to: $*
If the machine hung, THIS step caused it. Log: $LOG (last lines).
Restore the working driver: sudo rmmod sc0710; sudo modprobe sc0710
(DKMS module = culvert-perf build, backup at $GOOD_KO),
then: systemctl --user start pipewire.socket pipewire-pulse.socket pipewire wireplumber pipewire-pulse
and launch OBS plainly: obs (WAYLAND_DISPLAY=wayland-0 XDG_RUNTIME_DIR=/run/user/1000).
R
  sync
}
state() { sudo cat /proc/sc0710-state 2>/dev/null | sed -n 1,12p >> "$LOG"; sync; }
klog() { sudo dmesg | grep -E "sc0710|tenbit" | tail -${1:-25} >> "$LOG"; sync; }
wait_lock() { # wait until framesize line shows expected value
  local want=$1 t=0
  while [ $t -lt ${2:-30} ]; do
    if sudo cat /proc/sc0710-state 2>/dev/null | grep -q "framesize: $want"; then return 0; fi
    sleep 1; t=$((t+1))
  done; return 1
}
stop_audio() { systemctl --user stop pipewire.socket pipewire-pulse.socket wireplumber pipewire-pulse pipewire; sleep 1; }
start_audio() { systemctl --user start pipewire.socket pipewire-pulse.socket pipewire wireplumber pipewire-pulse; }
