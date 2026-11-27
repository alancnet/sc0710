#!/bin/bash
# sc0710-switch.sh p010|stock : swap the loaded capture driver.
#   p010  = the hdr-10bit build (~/work/hdr-10bit/sc0710/build/sc0710.ko):
#           YUYV/BGR24 as before plus the P010 HDR10 format
#   stock = the installed DKMS module (culvert-perf)
# Close OBS first. PipeWire is stopped for a moment because it holds the
# card's audio device, which blocks unloading the driver.
set -e
case "$1" in p010|stock) ;; *) echo "usage: $0 p010|stock" >&2; exit 2 ;; esac
if pgrep -x obs >/dev/null; then echo "Close OBS first." >&2; exit 1; fi
KO=$HOME/work/hdr-10bit/sc0710/build/sc0710.ko
systemctl --user stop pipewire.socket pipewire-pulse.socket wireplumber pipewire-pulse pipewire
trap 'systemctl --user start pipewire.socket pipewire-pulse.socket pipewire wireplumber pipewire-pulse' EXIT
sudo rmmod sc0710 2>/dev/null || true
if [ "$1" = p010 ]; then
	# insmod skips /etc/modprobe.d, so pass the same options by hand.
	sudo insmod "$KO" $(sed -n 's/^options sc0710 //p' /etc/modprobe.d/*sc0710*.conf)
else
	sudo modprobe sc0710
fi
udevadm settle  # wait for the device node permissions
v4l2-ctl -d /dev/video0 --list-formats | grep "\[" || true
