#!/usr/bin/env python3
"""Regenerate the comparison tables and CSV files from the published raw data.

Usage: python3 tools/make_tables.py   (run from the repository root)
Writes results/<batch>/summary-loadbench.csv, and for Batch 2 also
results/batch2-local/summary-kube-burner.csv and summary-clusterloader2.csv.
Prints Markdown tables to stdout.
"""
import csv
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent / "results"
BATCHES = {
    "batch1-wan": ["tachyk", "k3s", "k0s", "microk8s", "rke2", "talos", "kubeadm", "kubeone"],
    "batch2-local": ["tachyk", "k3s", "canonical-k8s", "k3d", "kind", "kubekey", "kubespray", "minikube", "kubeedge"],
}
LB_METRICS = [
    ("API read c=16 ops/s", "median", "api_read_c16.ops_per_s"),
    ("API read c=16 p99 ms", "median", "api_read_c16.p99_ms"),
    ("API read c=64 ops/s", "median", "api_read_c64.ops_per_s"),
    ("API read c=64 p99 ms", "median", "api_read_c64.p99_ms"),
    ("List 200 ConfigMaps c=16 ops/s", "median", "api_list_200_c16.ops_per_s"),
    ("List 200 ConfigMaps c=16 p99 ms", "median", "api_list_200_c16.p99_ms"),
    ("Write CRUD c=16 ops/s", "median", "api_write_c16.ops_per_s"),
    ("Write CRUD c=16 p99 ms", "median", "api_write_c16.p99_ms"),
    ("Write CRUD c=64 ops/s", "median", "api_write_c64.ops_per_s"),
    ("Write CRUD c=64 p99 ms", "median", "api_write_c64.p99_ms"),
    ("Watch fan-out events/s", "median", "watch_fanout.events_per_s"),
    ("Watch fan-out p50 ms", "median", "watch_fanout.p50_ms"),
    ("80-pod burst scheduled s", "median", "pod_burst.all_scheduled_s"),
    ("80-pod burst ready s", "median", "pod_burst.all_ready_s"),
    ("80-pod burst pods/s", "median", "pod_burst.pods_per_s"),
    ("Scale-down 80 to 0 s", "median", "pod_burst.scale_down_s"),
    ("CP RSS idle MB", "resources", "idle_cp_rss_mb"),
    ("CP RSS peak MB", "resources", "peak_cp_rss_mb"),
    ("CP peak CPU %", "resources", "peak_cp_cpu_pct"),
    ("Node memory idle MB", "resources", "idle_node_mem_used_mb"),
    ("Node memory peak MB", "resources", "peak_node_mem_used_mb"),
    ("Cold bootstrap API healthy s", "bootstrap", "api_healthy_s"),
    ("Cold bootstrap node Ready s", "bootstrap", "nodes_ready_s"),
    ("Errors", None, "errors_total"),
    ("Iterations", None, "iteration_count"),
]


def fmt(v):
    return "" if v is None else str(v)


def md(header, rows):
    out = ["| " + " | ".join(header) + " |", "|" + "---|" + "---:|" * (len(header) - 1)]
    for r in rows:
        out.append("| " + " | ".join(fmt(x) for x in r) + " |")
    return "\n".join(out)


def write_csv(path, header, rows):
    with open(path, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(header)
        w.writerows(rows)


def loadbench(batch, stacks):
    data = {s: json.loads((ROOT / batch / s / f"raw_{s}.json").read_text()) for s in stacks}
    rows = []
    for label, section, key in LB_METRICS:
        row = [label]
        for s in stacks:
            d = data[s]
            row.append(d[section][key] if section else d[key])
        rows.append(row)
    header = ["Metric"] + stacks
    write_csv(ROOT / batch / "summary-loadbench.csv", header, rows)
    print(f"## {batch}: loadbench\n")
    print(md(header, rows))
    print()
    print("Versions:")
    for s in stacks:
        m = data[s]["meta"]
        print(f"- {s}: {m.get('distro_version', '')} | Kubernetes {m.get('kubernetes_version', '')} | {m.get('runtime', '')} | {m.get('datastore', '')} | {m.get('cni', '')}")
    print()


def kube_burner(batch, stacks):
    rows = []
    for s in stacks:
        d = json.loads((ROOT / batch / s / "kube-burner" / "kube-burner-summary.json").read_text())
        nd = d["workloads"]["node-density"]
        ad = d["workloads"]["api-density"]
        q = nd["median"].get("podLatencyMs", {})
        def g(cond, pct):
            v = q.get(cond)
            if isinstance(v, dict):
                return v.get(pct)
            return None
        rows.append([
            s,
            g("PodScheduled", "P50"), g("PodScheduled", "P99"),
            g("Ready", "P50"), g("Ready", "P99"),
            nd["median"]["jobElapsedSeconds"].get("node-density"),
            nd["failedIterations"],
            ad["median"]["jobElapsedSeconds"].get("api-density"),
            ad["median"]["jobElapsedSeconds"].get("api-density-delete"),
            ad["failedIterations"],
        ])
    header = ["Stack", "PodScheduled P50 ms", "PodScheduled P99 ms", "Ready P50 ms", "Ready P99 ms",
              "node-density job elapsed s", "node-density failed iterations",
              "api-density create s", "api-density delete s", "api-density failed iterations"]
    write_csv(ROOT / batch / "summary-kube-burner.csv", header, rows)
    print(f"## {batch}: kube-burner 2.9.0 (medians of 3 iterations)\n")
    print(md(header, rows))
    print()
    return d


def cl2(batch, stacks):
    rows = []
    for s in stacks:
        d = json.loads((ROOT / batch / s / "clusterloader2" / "clusterloader2-summary.json").read_text())
        m = d["median"]
        ps = m["podStartupLatencyMs"]["pod_startup"]
        sr = m["podStartupLatencyMs"]["schedule_to_run"]
        exits = ",".join(str(i["exitCode"]) for i in d["iterations"])
        rows.append([
            s, ps["Perc50"], ps["Perc90"], ps["Perc99"], sr["Perc50"], sr["Perc99"],
            m["schedulingThroughputPerSecond"]["max"], m["wallSeconds"], exits, d["failedIterations"],
        ])
    header = ["Stack", "pod_startup P50 ms", "pod_startup P90 ms", "pod_startup P99 ms",
              "schedule_to_run P50 ms", "schedule_to_run P99 ms", "Scheduling throughput max pods/s",
              "Wall time s", "Exit codes (iter 1,2,3)", "Failed iterations"]
    write_csv(ROOT / batch / "summary-clusterloader2.csv", header, rows)
    print(f"## {batch}: ClusterLoader2 (medians of 3 iterations)\n")
    print(md(header, rows))
    print()


if __name__ == "__main__":
    for batch, stacks in BATCHES.items():
        loadbench(batch, stacks)
    b = "batch2-local"
    kube_burner(b, BATCHES[b])
    cl2(b, BATCHES[b])
