#!/usr/bin/env python3
"""Print one JSON sample of control-plane RSS and CPU plus node memory use.

Usage: sample_linux.py TARGET [TARGET ...]
A target matches a process when its comm equals the target (comm is cut to
15 characters by the kernel) or the executable path ends with /TARGET.
"""
import json
import subprocess
import sys
import time

targets = sys.argv[1:]
rss_kb = 0
cpu = 0.0
procs = {}
out = subprocess.check_output(["ps", "-eo", "pid,rss,pcpu,comm,args", "--no-headers"], text=True)
for line in out.splitlines():
    parts = line.split(None, 4)
    if len(parts) < 5:
        continue
    _pid, rss, pcpu, comm, args = parts
    exe = args.split()[0] if args.split() else ""
    for t in targets:
        if comm == t[:15] or exe == t or exe.endswith("/" + t):
            rss_kb += int(rss)
            cpu += float(pcpu)
            entry = procs.setdefault(t, {"rss_mb": 0.0, "cpu_pct": 0.0})
            entry["rss_mb"] = round(entry["rss_mb"] + int(rss) / 1024.0, 2)
            entry["cpu_pct"] = round(entry["cpu_pct"] + float(pcpu), 1)
            break

mem = {}
with open("/proc/meminfo") as f:
    for line in f:
        k, v = line.split(":", 1)
        mem[k.strip()] = int(v.strip().split()[0])
used = round((mem["MemTotal"] - mem["MemAvailable"]) / 1024.0, 1)
print(json.dumps({
    "ts": time.time(),
    "cp_rss_mb": round(rss_kb / 1024.0, 2),
    "cp_cpu_pct": round(cpu, 1),
    "node_mem_used_mb": used,
    "procs": procs,
}))
