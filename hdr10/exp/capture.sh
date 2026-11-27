#!/bin/bash
# capture.sh NAME PIXFMT NFRAMES : grab raw frames from /dev/video0
source $HOME/work/hdr-10bit/exp/lib.sh
name=$1 pf=$2 n=${3:-4}
resume "STREAMON + capture $n frames ($name, $pf) on /dev/video0"
log "capture $name: start ($pf x$n)"
timeout -k 5 30 v4l2-ctl -d /dev/video0 -v width=3840,height=2160,pixelformat=$pf \
  --stream-mmap --stream-skip=3 --stream-count=$n --stream-to=$CAPS/$name.raw >>"$LOG" 2>&1
rc=$?
log "capture $name: rc=$rc size=$(stat -c %s $CAPS/$name.raw 2>/dev/null)"
klog 12; state
