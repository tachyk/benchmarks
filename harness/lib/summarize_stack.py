#!/usr/bin/env python3
"""Combine loadbench iterations and resource samples for one stack."""
import json
import statistics
import sys
from pathlib import Path

stack_dir = Path(sys.argv[1])
stack = sys.argv[2]
k8s_ver = sys.argv[3]
runtime = sys.argv[4]
iterations = int(sys.argv[5])


def load_json(path):
    try:
        return json.loads(Path(path).read_text())
    except (OSError, json.JSONDecodeError):
        return None


def read_jsonl(path):
    rows = []
    try:
        for line in Path(path).read_text().splitlines():
            line = line.strip()
            if line:
                try:
                    rows.append(json.loads(line))
                except json.JSONDecodeError:
                    pass
    except OSError:
        pass
    return rows


def mean(values):
    values = [v for v in values if isinstance(v, (int, float))]
    return round(sum(values) / len(values), 2) if values else None


def peak(values):
    values = [v for v in values if isinstance(v, (int, float))]
    return round(max(values), 2) if values else None


idle = read_jsonl(stack_dir / "idle-samples.jsonl")
idle_rss = mean([s.get("cp_rss_mb") for s in idle])
idle_mem = mean([s.get("node_mem_used_mb") for s in idle])

runs = []
all_samples = []
for i in range(1, iterations + 1):
    data = load_json(stack_dir / f"loadbench-iter{i}.json")
    samples = read_jsonl(stack_dir / f"load-samples-iter{i}.jsonl")
    all_samples.extend(samples)
    if data is not None:
        runs.append(data)

# Talos reports cumulative CPU time. Convert consecutive samples to percent
# of one core, same unit as ps pcpu on Linux (100 = one core).
def talos_cpu_peaks(samples):
    pcts = []
    prev = None
    for s in samples:
        t = s.get("ts")
        c = s.get("cp_cpu_time_s")
        if prev and t and c is not None and prev[1] is not None and t > prev[0]:
            pcts.append(max(0.0, (c - prev[1]) / (t - prev[0]) * 100.0))
        prev = (t, c)
    return pcts

if stack == "talos":
    peak_cpu = peak(talos_cpu_peaks(all_samples))
else:
    peak_cpu = peak([s.get("cp_cpu_pct") for s in all_samples])

resources = {
    "idle_cp_rss_mb": idle_rss,
    "peak_cp_rss_mb": peak([s.get("cp_rss_mb") for s in all_samples]) or idle_rss,
    "peak_cp_cpu_pct": peak_cpu,
    "idle_node_mem_used_mb": idle_mem,
    "peak_node_mem_used_mb": peak([s.get("node_mem_used_mb") for s in all_samples]) or idle_mem,
    "idle_sample_count": len(idle),
    "load_sample_count": len(all_samples),
}

metrics = [
    ("api_read_c16", "ops_per_s"),
    ("api_read_c16", "p99_ms"),
    ("api_read_c64", "ops_per_s"),
    ("api_read_c64", "p99_ms"),
    ("api_list_200_c16", "ops_per_s"),
    ("api_list_200_c16", "p99_ms"),
    ("api_write_c16", "ops_per_s"),
    ("api_write_c16", "p99_ms"),
    ("api_write_c64", "ops_per_s"),
    ("api_write_c64", "p99_ms"),
    ("watch_fanout", "events_per_s"),
    ("watch_fanout", "p50_ms"),
    ("pod_burst", "all_scheduled_s"),
    ("pod_burst", "all_ready_s"),
    ("pod_burst", "pods_per_s"),
    ("pod_burst", "scale_down_s"),
]

median = {}
for group, key in metrics:
    vals = []
    for run in runs:
        v = (run.get(group) or {}).get(key)
        if isinstance(v, (int, float)):
            vals.append(v)
    median[f"{group}.{key}"] = round(statistics.median(vals), 3) if vals else None

errors = 0
for run in runs:
    for group in ("api_read_c16", "api_read_c64", "api_list_200_c16", "api_write_c16", "api_write_c64", "watch_fanout"):
        errors += int((run.get(group) or {}).get("errors") or 0)

meta = load_json(stack_dir / "meta.json") or {"stack": stack}
meta["kubernetes_version"] = k8s_ver
if runtime and "runtime" not in meta:
    meta["runtime"] = runtime
meta.setdefault("api_protocol", "HTTPS (TLS + HTTP/2, mTLS client cert)")

bootstrap = load_json(stack_dir / "bootstrap.json") or {}
result = {
    "meta": meta,
    "bootstrap": bootstrap,
    "resources": resources,
    "iterations": runs,
    "median": median,
    "errors_total": errors,
    "iteration_count": len(runs),
}
(stack_dir / ("raw_" + stack + ".json")).write_text(json.dumps(result, indent=2) + "\n")

lines = [f"# {stack}", ""]
lines.append(f"iterations: {len(runs)} / {iterations}")
lines.append(f"errors_total: {errors}")
lines.append("")
lines.append("| metric | median |")
lines.append("|---|---:|")
for k, v in median.items():
    lines.append(f"| {k} | {'' if v is None else v} |")
lines.append("")
for k, v in resources.items():
    lines.append(f"- {k}: {v}")
for k, v in bootstrap.items():
    lines.append(f"- bootstrap.{k}: {v}")
(stack_dir / "summary.md").write_text("\n".join(lines) + "\n")
