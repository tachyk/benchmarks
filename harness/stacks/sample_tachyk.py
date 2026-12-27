#!/usr/bin/env python3
"""Print one JSON sample of the RSS and CPU of the tachyk serve process.

Only "tachyk serve" is counted, as in the published 8-way run. The local
agent and net processes are node components, like kubelet on Kubernetes.
"""
import json
import subprocess
import time

rss_kb = 0
cpu = 0.0
out = subprocess.check_output(["ps", "-eo", "pid,rss,pcpu,comm,args", "--no-headers"], text=True)
for line in out.splitlines():
    parts = line.split(None, 4)
    if len(parts) < 5:
        continue
    _pid, rss, pcpu, comm, args = parts
    argv = args.split()
    if comm == "tachyk" and len(argv) >= 2 and argv[1] == "serve":
        rss_kb += int(rss)
        cpu += float(pcpu)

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
    "procs": {"tachyk-serve": {"rss_mb": round(rss_kb / 1024.0, 2), "cpu_pct": round(cpu, 1)}},
}))
