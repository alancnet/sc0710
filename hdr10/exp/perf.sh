#!/bin/bash
# perf.sh PIXFMT NFRAMES : stream, report v4l2-ctl fps and per-thread CPU
source $HOME/work/hdr-10bit/exp/lib.sh
pf=$1 n=${2:-600}
resume "perf: STREAMON $pf x$n"
log "perf $pf: start"
v4l2-ctl -d /dev/video0 -v width=3840,height=2160,pixelformat=$pf
v4l2-ctl -d /dev/video0 --get-fmt-video | grep -E "Pixel Format|Bytes per Line|Size Image|Colorspace|Transfer|YCbCr|Quantization" | tee -a $LOG
timeout -k 5 60 v4l2-ctl -d /dev/video0 --stream-mmap=4 --stream-count=$n --stream-to=/dev/null 2>&1 | tr "\r" "\n" | grep -oE "[0-9.]+ fps" | tail -3 > $CAPS/perf_$pf.fps &
sleep 3
# per-thread CPU over 5 s
python3 -I $H/exp/cpu.py 5 | tee -a $LOG
wait
log "perf $pf fps: $(tr '\n' ' ' < $CAPS/perf_$pf.fps)"
klog 6; state
