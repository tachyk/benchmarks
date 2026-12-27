#!/usr/bin/env python3
"""Summarize ClusterLoader2 reports for one stack.

Usage: summarize.py OUT_DIR STACK MODE CL2_VERSION CL2_COMMIT

Reads OUT_DIR/iter<N>/report/PodStartupLatency_*.json and
OUT_DIR/iter<N>/report/SchedulingThroughput_*.json written by
ClusterLoader2 and OUT_DIR/iter<N>/status.json written by
run-clusterloader2.sh, then writes OUT_DIR/clusterloader2-summary.json and
OUT_DIR/clusterloader2-summary.md.

Pod startup latencies are milliseconds. Scheduling throughput is pods per
second, sampled once per measurmentInterval.
"""
import glob
import json
import os
import statistics
import sys

METRICS = ("pod_startup", "schedule_to_watch", "schedule_to_run", "pod_running",
           "run_to_watch", "watch_to_running")
PERCS = ("Perc50", "Perc90", "Perc99")


def load_json(path):
    try:
        with open(path, encoding="utf-8") as fh:
            return json.load(fh)
    except (OSError, ValueError):
        return None


def iteration_dirs(out_dir):
    dirs = glob.glob(os.path.join(out_dir, "iter*"))
    return sorted(dirs, key=lambda p: int(os.path.basename(p)[4:] or 0))


def read_startup(report_dir):
    result = {}
    for path in sorted(glob.glob(os.path.join(report_dir, "PodStartupLatency_*.json"))):
        doc = load_json(path)
        if not isinstance(doc, dict):
            continue
        for item in doc.get("dataItems", []):
            metric = (item.get("labels") or {}).get("Metric")
            if metric:
                result[metric] = {p: (item.get("data") or {}).get(p) for p in PERCS}
        break
    return result


def read_throughput(report_dir):
    for path in sorted(glob.glob(os.path.join(report_dir, "SchedulingThroughput_*.json"))):
        doc = load_json(path)
        if isinstance(doc, dict):
            return {k: doc.get(k) for k in ("perc50", "perc90", "perc99", "max")}
    return {}


def read_iteration(path):
    status = load_json(os.path.join(path, "status.json")) or {}
    report_dir = os.path.join(path, "report")
    startup = read_startup(report_dir)
    throughput = read_throughput(report_dir)
    errors = []
    if status.get("exitCode") not in (0, None):
        errors.append("clusterloader2 exit code %s" % status.get("exitCode"))
    if not startup:
        errors.append("no PodStartupLatency report found")
    if not throughput:
        errors.append("no SchedulingThroughput report found")
    return {
        "iteration": int(os.path.basename(path)[4:] or 0),
        "exitCode": status.get("exitCode"),
        "wallSeconds": status.get("wallSeconds"),
        "podStartupLatencyMs": startup,
        "schedulingThroughputPerSecond": throughput,
        "errors": errors,
    }


def median(values):
    values = [v for v in values if isinstance(v, (int, float))]
    return round(statistics.median(values), 2) if values else None


def fmt(value):
    if value is None:
        return "-"
    if isinstance(value, float):
        return ("%.2f" % value).rstrip("0").rstrip(".")
    return str(value)


def main():
    if len(sys.argv) != 6:
        sys.exit("usage: summarize.py OUT_DIR STACK MODE CL2_VERSION CL2_COMMIT")
    out_dir, stack, mode, version, commit = sys.argv[1:6]
    iterations = [read_iteration(p) for p in iteration_dirs(out_dir)]
    med_startup = {}
    for metric in METRICS:
        per = {}
        for p in PERCS:
            value = median([(it["podStartupLatencyMs"].get(metric) or {}).get(p) for it in iterations])
            if value is not None:
                per[p] = value
        if per:
            med_startup[metric] = per
    med_throughput = {}
    for k in ("perc50", "perc90", "perc99", "max"):
        value = median([it["schedulingThroughputPerSecond"].get(k) for it in iterations])
        if value is not None:
            med_throughput[k] = value
    summary = {
        "tool": "clusterloader2",
        "clusterLoader2Version": version,
        "clusterLoader2Commit": commit,
        "stack": stack,
        "mode": mode,
        "iterations": iterations,
        "median": {
            "podStartupLatencyMs": med_startup,
            "schedulingThroughputPerSecond": med_throughput,
            "wallSeconds": median([it["wallSeconds"] for it in iterations]),
        },
        "failedIterations": sum(1 for it in iterations if it["errors"]),
    }
    with open(os.path.join(out_dir, "clusterloader2-summary.json"), "w", encoding="utf-8") as fh:
        json.dump(summary, fh, indent=2)
        fh.write("\n")

    lines = [
        "# ClusterLoader2 results: %s" % stack,
        "",
        "- ClusterLoader2: kubernetes/perf-tests %s" % commit,
        "- load generator mode: %s" % mode,
        "",
        "## Pod startup latency (ms) and scheduling throughput (pods/s)",
        "",
        "| Iteration | pod_startup P50 | pod_startup P90 | pod_startup P99 | schedule_to_run P50 | schedule_to_run P99 | Throughput P50 | Throughput max | Wall time (s) | Errors |",
        "|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|",
    ]
    for it in iterations:
        s = it["podStartupLatencyMs"]
        t = it["schedulingThroughputPerSecond"]
        lines.append("| %d | %s | %s | %s | %s | %s | %s | %s | %s | %s |" % (
            it["iteration"],
            fmt((s.get("pod_startup") or {}).get("Perc50")),
            fmt((s.get("pod_startup") or {}).get("Perc90")),
            fmt((s.get("pod_startup") or {}).get("Perc99")),
            fmt((s.get("schedule_to_run") or {}).get("Perc50")),
            fmt((s.get("schedule_to_run") or {}).get("Perc99")),
            fmt(t.get("perc50")),
            fmt(t.get("max")),
            fmt(it["wallSeconds"]),
            "; ".join(it["errors"]) or "0",
        ))
    lines.append("| median | %s | %s | %s | %s | %s | %s | %s | %s | %d failed |" % (
        fmt((med_startup.get("pod_startup") or {}).get("Perc50")),
        fmt((med_startup.get("pod_startup") or {}).get("Perc90")),
        fmt((med_startup.get("pod_startup") or {}).get("Perc99")),
        fmt((med_startup.get("schedule_to_run") or {}).get("Perc50")),
        fmt((med_startup.get("schedule_to_run") or {}).get("Perc99")),
        fmt(med_throughput.get("perc50")),
        fmt(med_throughput.get("max")),
        fmt(summary["median"]["wallSeconds"]),
        summary["failedIterations"],
    ))
    lines.append("")
    with open(os.path.join(out_dir, "clusterloader2-summary.md"), "w", encoding="utf-8") as fh:
        fh.write("\n".join(lines))


if __name__ == "__main__":
    main()
