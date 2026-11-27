#!/usr/bin/env python3
"""cpu.py SECONDS : per-thread CPU (% of one core) over a window, top consumers,
plus total kworker share and whole-system busy cores."""
import os, sys, time
def snap():
    d = {}
    for pid in os.listdir('/proc'):
        if not pid.isdigit(): continue
        try:
            for tid in os.listdir(f'/proc/{pid}/task'):
                try:
                    s = open(f'/proc/{pid}/task/{tid}/stat').read()
                    comm = s[s.index('(')+1:s.rindex(')')]
                    f = s[s.rindex(')')+2:].split()
                    d[tid] = (comm, int(f[11]) + int(f[12]))
                except OSError: pass
        except OSError: pass
    return d
def total():
    f = open('/proc/stat').readline().split()[1:]
    v = list(map(int, f)); return sum(v), v[3] + v[4]
T = float(sys.argv[1]) if len(sys.argv) > 1 else 5
hz = os.sysconf('SC_CLK_TCK')
a, (t0, i0) = snap(), total(); time.sleep(T); b, (t1, i1) = snap(), total()
rows = []
for tid, (comm, t) in b.items():
    dt = t - a.get(tid, (comm, t))[1] if tid in a else t
    if dt > 0: rows.append((dt / hz / T * 100, comm, tid))
rows.sort(reverse=True)
for pct, comm, tid in rows[:12]: print(f'{pct:6.1f}%  {comm} ({tid})')
kw = sum(p for p, c, _ in rows if c.startswith('kworker'))
ncpu = os.cpu_count()
print(f'kworkers total {kw:.1f}% of a core; system busy {(1 - (i1 - i0) / (t1 - t0)) * ncpu:.2f} cores of {ncpu}')
