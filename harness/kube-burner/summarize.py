#!/usr/bin/env python3
"""Summarize kube-burner local-indexer output for one stack.

Usage: summarize.py OUT_DIR STACK MODE KUBE_BURNER_VERSION

Reads OUT_DIR/<workload>/iter<N>/collected-metrics/*.json written by
kube-burner and OUT_DIR/<workload>/iter<N>/status.json written by
run-kube-burner.sh, then writes OUT_DIR/kube-burner-summary.json and
OUT_DIR/kube-burner-summary.md.

Pod latency values reported by kube-burner are milliseconds.
"""
import glob
import json
import os
import re
import statistics
from datetime import datetime
import sys

CONDITIONS = ("PodScheduled", "Initialized", "ContainersReady", "Ready")
QUANTILES = ("P50", "P95", "P99", "avg", "max")


def load_json(path):
    try:
        with open(path, encoding="utf-8") as fh:
            return json.load(fh)
    except (OSError, ValueError):
        return None


def docs_by_metric(metrics_dir, prefix):
    docs = []
    for path in sorted(glob.glob(os.path.join(metrics_dir, prefix + "*.json"))):
        data = load_json(path)
        if isinstance(data, list):
            docs.extend(d for d in data if isinstance(d, dict))
        elif isinstance(data, dict):
            docs.append(data)
    return docs


def precise_seconds(start, end):
    """Job duration from the jobSummary timestamps.

    kube-burner rounds elapsedTime to whole seconds, which hides
    sub-second jobs such as the api-density create job.
    """
    if not start or not end:
        return None
    try:
        t0 = datetime.fromisoformat(re.sub(r"(\.\d{6})\d+", r"\1", start.replace("Z", "+00:00")))
        t1 = datetime.fromisoformat(re.sub(r"(\.\d{6})\d+", r"\1", end.replace("Z", "+00:00")))
    except ValueError:
        return None
    return round((t1 - t0).total_seconds(), 3)


def iteration_dirs(out_dir, workload):
    dirs = glob.glob(os.path.join(out_dir, workload, "iter*"))
    return sorted(dirs, key=lambda p: int(os.path.basename(p)[4:] or 0))


def read_iteration(path):
    status = load_json(os.path.join(path, "status.json")) or {}
    metrics_dir = os.path.join(path, "collected-metrics")
    quantiles = {}
    for doc in docs_by_metric(metrics_dir, "podLatencyQuantilesMeasurement"):
        name = doc.get("quantileName")
        if name:
            quantiles[name] = {q: doc.get(q) for q in QUANTILES}
    samples = docs_by_metric(metrics_dir, "podLatencyMeasurement")
    jobs = []
    for doc in docs_by_metric(metrics_dir, "jobSummary"):
        cfg = doc.get("jobConfig") or {}
        jobs.append({
            "job": cfg.get("name"),
            "jobType": cfg.get("jobType", "create"),
            "elapsedSeconds": doc.get("elapsedTime"),
            "elapsedSecondsPrecise": precise_seconds(doc.get("timestamp"), doc.get("endTimestamp")),
            "passed": doc.get("passed"),
            "executionErrors": doc.get("executionErrors") or None,
            "uuid": doc.get("uuid"),
        })
    errors = []
    if status.get("exitCode") not in (0, None):
        errors.append("kube-burner exit code %s" % status.get("exitCode"))
    for job in jobs:
        if job["passed"] is False:
            errors.append("job %s did not pass%s" % (
                job["job"],
                ": " + job["executionErrors"] if job["executionErrors"] else ""))
    if not jobs:
        errors.append("no jobSummary document found")
    return {
        "iteration": int(os.path.basename(path)[4:] or 0),
        "exitCode": status.get("exitCode"),
        "wallSeconds": status.get("wallSeconds"),
        "podLatencySamples": len(samples),
        "podLatencyQuantilesMs": quantiles,
        "jobs": jobs,
        "errors": errors,
    }


def median(values):
    values = [v for v in values if isinstance(v, (int, float))]
    return round(statistics.median(values), 2) if values else None


def summarize_workload(out_dir, workload):
    iterations = [read_iteration(p) for p in iteration_dirs(out_dir, workload)]
    med = {"podLatencyMs": {}, "jobElapsedSeconds": {}}
    for cond in CONDITIONS:
        per_q = {}
        for q in QUANTILES:
            value = median([
                (it["podLatencyQuantilesMs"].get(cond) or {}).get(q)
                for it in iterations
            ])
            if value is not None:
                per_q[q] = value
        if per_q:
            med["podLatencyMs"][cond] = per_q
    job_names = []
    for it in iterations:
        for job in it["jobs"]:
            if job["job"] and job["job"] not in job_names:
                job_names.append(job["job"])
    for name in job_names:
        med["jobElapsedSeconds"][name] = median([
            job["elapsedSecondsPrecise"] if job.get("elapsedSecondsPrecise") is not None else job["elapsedSeconds"]
            for it in iterations for job in it["jobs"]
            if job["job"] == name
        ])
    med["wallSeconds"] = median([it["wallSeconds"] for it in iterations])
    return {
        "iterations": iterations,
        "median": med,
        "failedIterations": sum(1 for it in iterations if it["errors"]),
    }


def fmt(value):
    if value is None:
        return "-"
    if isinstance(value, float):
        return ("%.2f" % value).rstrip("0").rstrip(".")
    return str(value)


def write_markdown(path, summary):
    lines = [
        "# kube-burner results: %s" % summary["stack"],
        "",
        "- kube-burner: %s" % summary["kubeBurnerVersion"],
        "- load generator mode: %s" % summary["mode"],
        "",
    ]
    node = summary["workloads"].get("node-density")
    if node:
        lines += [
            "## node-density (pod startup latency, ms)",
            "",
            "| Iteration | PodScheduled P50 | PodScheduled P99 | ContainersReady P50 | ContainersReady P99 | Ready P50 | Ready P95 | Ready P99 | Job elapsed (s) | Errors |",
            "|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|",
        ]
        for it in node["iterations"]:
            q = it["podLatencyQuantilesMs"]
            elapsed = ", ".join(
                fmt(j.get("elapsedSecondsPrecise", j["elapsedSeconds"]))
                for j in it["jobs"] if j["job"] == "node-density")
            lines.append("| %d | %s | %s | %s | %s | %s | %s | %s | %s | %s |" % (
                it["iteration"],
                fmt((q.get("PodScheduled") or {}).get("P50")),
                fmt((q.get("PodScheduled") or {}).get("P99")),
                fmt((q.get("ContainersReady") or {}).get("P50")),
                fmt((q.get("ContainersReady") or {}).get("P99")),
                fmt((q.get("Ready") or {}).get("P50")),
                fmt((q.get("Ready") or {}).get("P95")),
                fmt((q.get("Ready") or {}).get("P99")),
                elapsed or "-",
                "; ".join(it["errors"]) or "0",
            ))
        m = node["median"]["podLatencyMs"]
        lines.append("| median | %s | %s | %s | %s | %s | %s | %s | %s | %d failed |" % (
            fmt((m.get("PodScheduled") or {}).get("P50")),
            fmt((m.get("PodScheduled") or {}).get("P99")),
            fmt((m.get("ContainersReady") or {}).get("P50")),
            fmt((m.get("ContainersReady") or {}).get("P99")),
            fmt((m.get("Ready") or {}).get("P50")),
            fmt((m.get("Ready") or {}).get("P95")),
            fmt((m.get("Ready") or {}).get("P99")),
            fmt(node["median"]["jobElapsedSeconds"].get("node-density")),
            node["failedIterations"],
        ))
        lines.append("")
    api = summary["workloads"].get("api-density")
    if api:
        lines += [
            "## api-density (ConfigMaps, Secrets and Services)",
            "",
            "| Iteration | Create elapsed (s) | Delete elapsed (s) | Wall time (s) | Errors |",
            "|---:|---:|---:|---:|---|",
        ]
        for it in api["iterations"]:
            create = [j.get("elapsedSecondsPrecise") for j in it["jobs"] if j["job"] == "api-density"]
            delete = [j.get("elapsedSecondsPrecise") for j in it["jobs"] if j["job"] == "api-density-delete"]
            lines.append("| %d | %s | %s | %s | %s |" % (
                it["iteration"],
                fmt(create[0]) if create else "-",
                fmt(delete[0]) if delete else "-",
                fmt(it["wallSeconds"]),
                "; ".join(it["errors"]) or "0",
            ))
        jm = api["median"]["jobElapsedSeconds"]
        lines.append("| median | %s | %s | %s | %d failed |" % (
            fmt(jm.get("api-density")),
            fmt(jm.get("api-density-delete")),
            fmt(api["median"]["wallSeconds"]),
            api["failedIterations"],
        ))
        lines.append("")
    with open(path, "w", encoding="utf-8") as fh:
        fh.write("\n".join(lines))


def main():
    if len(sys.argv) != 5:
        sys.exit("usage: summarize.py OUT_DIR STACK MODE KUBE_BURNER_VERSION")
    out_dir, stack, mode, version = sys.argv[1:5]
    workloads = {}
    for workload in ("node-density", "api-density"):
        if iteration_dirs(out_dir, workload):
            workloads[workload] = summarize_workload(out_dir, workload)
    summary = {
        "tool": "kube-burner",
        "kubeBurnerVersion": version,
        "stack": stack,
        "mode": mode,
        "workloads": workloads,
    }
    with open(os.path.join(out_dir, "kube-burner-summary.json"), "w", encoding="utf-8") as fh:
        json.dump(summary, fh, indent=2)
        fh.write("\n")
    write_markdown(os.path.join(out_dir, "kube-burner-summary.md"), summary)


if __name__ == "__main__":
    main()
