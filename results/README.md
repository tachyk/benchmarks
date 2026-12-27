# Results

- `batch1-wan/`: Batch 1, 2026-12-26, loadbench on a separate machine (WAN round trip included). Stacks: tachyk, k3s, k0s, MicroK8s, RKE2, Talos Linux, kubeadm, KubeOne.
- `batch2-local/`: Batch 2, 2026-12-26 to 2026-12-27, loadbench, kube-burner 2.9.0 and ClusterLoader2 on the server (no WAN round trip). Stacks: tachyk, k3s, Canonical Kubernetes, Kubespray, KubeKey, kind, Minikube, k3d, and the dedicated KubeEdge rerun in `kubeedge/`. The first KubeEdge attempt failed during bootstrap; its status files are in `kubeedge-bootstrap-failed/`.

Per stack:

| File | Content |
|---|---|
| `summary.md` | Median table written by the harness for that stack |
| `raw_<stack>.json` | Metadata, bootstrap times, resource summary, all iterations, medians, error count |
| `meta.json` | Distribution, datastore, CNI, runtime and Kubernetes version |
| `bootstrap.json` | Cold bootstrap time to API healthy and to node Ready |
| `hardware.txt` | `uname`, OS release, `lscpu`, memory, disks, governor and NUMA layout of the server |
| `loadbench-iterN.json` | Full loadbench output of iteration N |
| `loadbench-iterN.log` | loadbench progress output of iteration N |
| `idle-samples.jsonl`, `load-samples-iterN.jsonl` | Control-plane RSS/CPU and node memory samples |
| `loadgen-mode.txt`, `local-healthz-rtt-s.txt` | Batch 2 only: load generator placement and local `/healthz` request times |
| `kube-burner/` | Batch 2 only: kube-burner summaries, job summaries, pod latency measurements and exit status per iteration |
| `clusterloader2/` | Batch 2 only: ClusterLoader2 summaries, measurement reports, JUnit output and exit status per iteration |
| `status.txt`, `error.txt` | Batch 2 only: stack status and recorded step failures |

`summary-loadbench.csv`, `summary-kube-burner.csv` and `summary-clusterloader2.csv` are written by `python3 tools/make_tables.py`.

Server public IP addresses, server IDs and host identifiers are replaced with placeholders. Kubeconfigs, certificates, keys and tokens are not included.
