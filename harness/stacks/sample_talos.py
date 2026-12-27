#!/usr/bin/env python3
"""Print one JSON sample of Talos control-plane RSS and node memory use.

Uses "talosctl processes" and "talosctl memory", because Talos has no SSH.
CPU is reported as cumulative CPU time; the caller converts deltas to percent
when it has two samples. A single sample stores cpu_time_s.
"""
import json
import re
import subprocess
import sys
import time

talosctl, talosconfig, node = sys.argv[1:4]
targets = ("kube-apiserver", "etcd", "kube-controller-manager", "kube-scheduler")

def to_mb(num, unit):
    num = float(num)
    unit = (unit or "").upper()
    if unit in ("", "B"):
        return num / (1024 * 1024)
    if unit.startswith("K"):
        return num / 1024.0
    if unit.startswith("M"):
        return num
    if unit.startswith("G"):
        return num * 1024.0
    return num

procs = {}
out = subprocess.check_output(
    [talosctl, "--talosconfig", talosconfig, "-e", node, "-n", node, "processes"],
    text=True, timeout=20,
)
pattern = re.compile(
    r"^\S+\s+\d+\s+\S+\s+\d+\s+([0-9.]+)s?\s+([0-9.]+)\s*([KMGTP]?i?B)\s+([0-9.]+)\s*([KMGTP]?i?B)\s+(.*)$",
    re.I,
)
for line in out.splitlines()[1:]:
    m = pattern.match(line.strip())
    if not m:
        continue
    cmd = m.group(6)
    for t in targets:
        if t in cmd:
            mb = round(to_mb(m.group(4), m.group(5)), 2)
            cpu_s = float(m.group(1))
            if t not in procs or mb > procs[t]["rss_mb"]:
                procs[t] = {"rss_mb": mb, "cpu_time_s": cpu_s}
            break

mem_total = 0.0
mem_avail = 0.0
mout = subprocess.check_output(
    [talosctl, "--talosconfig", talosconfig, "-e", node, "-n", node, "memory"],
    text=True, timeout=20,
)
for line in mout.splitlines():
    parts = line.split()
    if len(parts) >= 8 and parts[0] == node:
        try:
            mem_total = float(parts[1])
            mem_avail = float(parts[7])
        except ValueError:
            pass

print(json.dumps({
    "ts": time.time(),
    "cp_rss_mb": round(sum(v["rss_mb"] for v in procs.values()), 2),
    "cp_cpu_time_s": round(sum(v.get("cpu_time_s", 0.0) for v in procs.values()), 3),
    "cp_cpu_pct": None,
    "node_mem_used_mb": round(mem_total - mem_avail, 1) if mem_total else 0.0,
    "procs": procs,
}))
