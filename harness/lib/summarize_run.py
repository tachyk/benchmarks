#!/usr/bin/env python3
"""Build a comparison table from per-stack raw_<stack>.json files."""
import json
import sys
from pathlib import Path

run_dir = Path(sys.argv[1])
order = ["tachyk", "k3s", "k0s", "microk8s", "rke2", "talos", "kubeadm", "kubeone"]

rows = {}
for d in sorted(p for p in run_dir.iterdir() if p.is_dir()):
    raw = d / f"raw_{d.name}.json"
    if not raw.exists():
        continue
    rows[d.name] = json.loads(raw.read_text())

stacks = [s for s in order if s in rows] + [s for s in rows if s not in order]

metrics = [
    ("API read c=16 ops/s", "api_read_c16.ops_per_s"),
    ("API read c=16 p99 ms", "api_read_c16.p99_ms"),
    ("API read c=64 ops/s", "api_read_c64.ops_per_s"),
    ("API read c=64 p99 ms", "api_read_c64.p99_ms"),
    ("List 200 ConfigMaps c=16 ops/s", "api_list_200_c16.ops_per_s"),
    ("List 200 ConfigMaps c=16 p99 ms", "api_list_200_c16.p99_ms"),
    ("Write CRUD c=16 ops/s", "api_write_c16.ops_per_s"),
    ("Write CRUD c=16 p99 ms", "api_write_c16.p99_ms"),
    ("Write CRUD c=64 ops/s", "api_write_c64.ops_per_s"),
    ("Write CRUD c=64 p99 ms", "api_write_c64.p99_ms"),
    ("Watch fan-out events/s", "watch_fanout.events_per_s"),
    ("Watch fan-out p50 ms", "watch_fanout.p50_ms"),
    ("80-pod burst scheduled s", "pod_burst.all_scheduled_s"),
    ("80-pod burst ready s", "pod_burst.all_ready_s"),
    ("80-pod burst pods/s", "pod_burst.pods_per_s"),
    ("Scale-down 80 to 0 s", "pod_burst.scale_down_s"),
]

def cell(v):
    return "" if v is None else str(v)

lines = ["# Scaleway Elastic Metal benchmark", ""]
lines.append("Values are medians across measured loadbench iterations. Raw files are next to this summary.")
lines.append("")
header = "| Metric | " + " | ".join(stacks) + " |"
sep = "|---|" + "|".join(["---:"] * len(stacks)) + "|"
lines.append(header)
lines.append(sep)
for label, key in metrics:
    vals = [cell((rows[s].get("median") or {}).get(key)) for s in stacks]
    lines.append("| " + label + " | " + " | ".join(vals) + " |")

extra = [
    ("CP RSS idle MB", lambda r: (r.get("resources") or {}).get("idle_cp_rss_mb")),
    ("CP RSS peak MB", lambda r: (r.get("resources") or {}).get("peak_cp_rss_mb")),
    ("CP peak CPU %", lambda r: (r.get("resources") or {}).get("peak_cp_cpu_pct")),
    ("Node memory idle MB", lambda r: (r.get("resources") or {}).get("idle_node_mem_used_mb")),
    ("Node memory peak MB", lambda r: (r.get("resources") or {}).get("peak_node_mem_used_mb")),
    ("Cold bootstrap API healthy s", lambda r: (r.get("bootstrap") or {}).get("api_healthy_s")),
    ("Cold bootstrap node Ready s", lambda r: (r.get("bootstrap") or {}).get("nodes_ready_s")),
    ("Errors", lambda r: r.get("errors_total")),
    ("Iterations", lambda r: r.get("iteration_count")),
]
for label, fn in extra:
    vals = [cell(fn(rows[s])) for s in stacks]
    lines.append("| " + label + " | " + " | ".join(vals) + " |")

lines.append("")
lines.append("## Versions")
lines.append("")
for s in stacks:
    meta = rows[s].get("meta") or {}
    lines.append(f"- {s}: {meta.get('distro_version', '')}; Kubernetes {meta.get('kubernetes_version', '')}; {meta.get('datastore', '')}; {meta.get('cni', '')}")

(run_dir / "summary.md").write_text("\n".join(lines) + "\n")
(run_dir / "summary.json").write_text(json.dumps(rows, indent=2) + "\n")
print(run_dir / "summary.md")
