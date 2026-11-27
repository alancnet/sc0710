#!/bin/bash
# Create the HDR OBS's portable config: profile "HDR" (P010, Rec. 2100 PQ,
# NVENC HEVC 10-bit, hybrid MP4) and scene collection "HDR" (a copy of the
# system OBS's scene with the V4L2 source set to P010). Reads, never writes,
# the system OBS config. Safe to re-run: it only replaces its own files.
set -e
SYS=$HOME/.config/obs-studio
C=$HOME/work/obs-hdr/install/config/obs-studio
REC=$HOME/work/obs-hdr/recordings
mkdir -p "$C/basic/profiles/HDR" "$C/basic/scenes" "$REC"
cp "$SYS/global.ini" "$C/global.ini"
python3 -I - "$SYS" "$C" "$REC" <<'PY'
import configparser, json, sys
sys_dir, c, rec = sys.argv[1:]
u = configparser.RawConfigParser(); u.optionxform = str
u.read(f'{sys_dir}/user.ini')
for sec in ('General', 'Basic', 'BasicWindow'):
    if not u.has_section(sec): u.add_section(sec)
u.set('General', 'ConfirmOnExit', 'false')   # SIGTERM stops a recording cleanly
u.set('Basic', 'Profile', 'HDR'); u.set('Basic', 'ProfileDir', 'HDR')
u.set('Basic', 'SceneCollection', 'HDR'); u.set('Basic', 'SceneCollectionFile', 'HDR.json')
with open(f'{c}/user.ini', 'w') as f: u.write(f, space_around_delimiters=False)

p = configparser.RawConfigParser(); p.optionxform = str
p.read(f'{sys_dir}/basic/profiles/Untitled/basic.ini')
p.set('General', 'Name', 'HDR')
p.set('Output', 'Mode', 'Advanced')
p.set('Output', 'FilenameFormatting', 'HDR %CCYY-%MM-%DD %hh-%mm-%ss')
for k, v in {'RecType': 'Standard', 'RecFilePath': rec, 'RecFormat2': 'hybrid_mp4',
             'RecEncoder': 'obs_nvenc_hevc_tex', 'RecTracks': '1', 'RecUseRescale': 'false',
             'RecAudioEncoder': 'ffmpeg_aac', 'AudioEncoder': 'ffmpeg_aac'}.items():
    p.set('AdvOut', k, v)
for k, v in {'ColorFormat': 'P010', 'ColorSpace': '2100PQ', 'ColorRange': 'Partial'}.items():
    p.set('Video', k, v)
with open(f'{c}/basic/profiles/HDR/basic.ini', 'w') as f: p.write(f, space_around_delimiters=False)
json.dump({'rate_control': 'CQP', 'cqp': 18, 'preset': 'p5', 'profile': 'main10',
           'multipass': 'qres', 'tune': 'hq'},
          open(f'{c}/basic/profiles/HDR/recordEncoder.json', 'w'))

s = json.load(open(f'{sys_dir}/basic/scenes/Untitled.json'))
s['name'] = 'HDR'
for src in s['sources']:
    if src['id'] == 'v4l2_input':
        src['settings']['pixelformat'] = 0x30313050   # 'P010'
json.dump(s, open(f'{c}/basic/scenes/HDR.json', 'w'), indent=4)
PY
echo "HDR OBS config written to $C (recordings: $REC)"
