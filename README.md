# tachyk benchmarks

Reproducible bare-metal benchmark results for [tachyk](https://github.com/tachyk/tachyk), a Kubernetes-compatible, RAM-first container orchestrator written in Rust, compared with common Kubernetes distributions and installers.

All numbers in this repository come from measurements on dedicated Scaleway Elastic Metal servers. Nothing is modelled or estimated. Every table can be regenerated from the raw files with `python3 tools/make_tables.py`.

## Contents

- `harness/`: the benchmark scripts, stack installers, workload definitions and the loadbench source.
- `results/batch1-wan/`: Batch 1, load generator on a separate machine (WAN round trip included).
- `results/batch2-local/`: Batch 2, load generator on the server itself (no WAN round trip), plus kube-burner 2.9.0 and ClusterLoader2, and the dedicated KubeEdge rerun.
- `tools/make_tables.py`: rebuilds the CSV summaries and Markdown tables from the raw JSON.

## Hardware

Both batches ran sequentially on one Scaleway Elastic Metal EM-B212X-SSD server in `fr-par-2`, with a fresh Ubuntu 24.04.5 LTS install (kernel `6.8.0-146-generic`) before each stack. The two batches used two different physical servers, and `lscpu` reported different CPU models:

| | Batch 1 (`batch1-wan`) | Batch 2 (`batch2-local`) |
|---|---|---|
| Offer | Scaleway Elastic Metal EM-B212X-SSD, fr-par-2 | Scaleway Elastic Metal EM-B212X-SSD, fr-par-2 |
| CPU reported by `lscpu` | 2x Intel Xeon E5-2650 v2 @ 2.60 GHz | 2x Intel Xeon E5-2640 v3 @ 2.60 GHz |
| Cores / threads | 16 cores / 32 threads | 16 cores / 32 threads |
| Memory | 251 GiB | 251 GiB |
| Disks | 2x WDC PC SA530 953.9 GB SATA SSD | 2x WDC PC SA530 953.9 GB SATA SSD |
| CPU frequency governor | schedutil | schedutil |
| OS | Ubuntu 24.04.5 LTS | Ubuntu 24.04.5 LTS |
| Load generator | separate machine, via the server public IP | on the server, against `https://127.0.0.1:6443` |
| Date | 2026-12-26 | 2026-12-26 to 2026-12-27 |

The Scaleway catalog lists EM-B212X-SSD with Xeon E5-2620 v4 CPUs. The CPUs reported on the delivered servers differ from that listing and from each other, so Batch 1 and Batch 2 numbers must not be compared with each other directly. Compare stacks within one batch only.

Each server is one node. Every stack runs as a single-node cluster, and the 80-pod burst is scheduled on that node. Control-plane taints were removed where a distribution sets them (kubeadm, KubeOne), k0s used `--single`, and Talos allowed scheduling on control planes.

## Stacks and versions

### Batch 1

| Stack | Distribution | Kubernetes | Runtime | Datastore | CNI |
|---|---|---|---|---|---|
| tachyk | tachyk v0.4.0-prep f0f46ab (binary reports `tachyk 0.3.0`) | v1.38.0-tachyk | crun 1.14.1 | in-memory MVCC + io_uring async WAL | tachyk-net |
| k3s | k3s v1.37.4+k3s1 | v1.37.4+k3s1 | containerd 2.3.8-k3s1 | SQLite via Kine | Flannel |
| k0s | k0s v1.37.4+k0s.0 | v1.37.4+k0s | containerd 2.3.8 | etcd | Kube-Router |
| MicroK8s | MicroK8s v1.37.4 revision 9767 | v1.37.4 | containerd 2.4.3 | dqlite | Calico |
| RKE2 | RKE2 v1.37.4+rke2r1 | v1.37.4+rke2r1 | containerd 2.3.8-k3s1 | etcd | Canal |
| Talos Linux | Talos Linux v1.15.0 | v1.38.0 | containerd 2.3.9 | etcd (encrypted) | Flannel |
| kubeadm | vanilla Kubernetes v1.38.0 | v1.38.0 | containerd 2.2.1 | etcd | Flannel |
| KubeOne | Kubermatic KubeOne 1.15.2 | v1.37.4 | containerd 2.2.6 | etcd | Canal |

### Batch 2

| Stack | Distribution | Kubernetes | Runtime | Datastore | CNI |
|---|---|---|---|---|---|
| tachyk | tachyk v0.4.0-prep f0f46ab (binary reports `tachyk 0.3.0`) | v1.38.0-tachyk | crun 1.14.1 | in-memory MVCC + io_uring async WAL | tachyk-net |
| k3s | k3s v1.37.4+k3s1 | v1.37.4+k3s1 | containerd 2.3.8-k3s1 | SQLite via Kine | Flannel |
| Canonical Kubernetes | k8s snap, channel 1.36-classic/stable (metadata collection failed) | v1.36.8 | containerd 2.3.8 | not recorded | not recorded |
| Kubespray | Kubespray v2.32.0 | v1.36.4 | containerd 2.3.5 | etcd | Calico |
| KubeKey | KubeKey (KubeSphere), harness default v4.0.10 | v1.37.0 | containerd 2.3.3 | etcd | Calico |
| kind | kind v0.33.0 | v1.37.0 | containerd 2.3.4 | etcd | kindnet |
| Minikube | Minikube v1.39.0, Docker driver | v1.37.0 | containerd 2.3.4 | etcd | kindnet |
| k3d | k3d v5.9.0 | v1.35.5+k3s1 | containerd 2.2.3-k3s1 | SQLite via Kine | Flannel |
| KubeEdge | KubeEdge 1.23.1 on kubeadm v1.34.2 (harness defaults), dedicated rerun | v1.34.2 | containerd 2.2.1 | etcd (kubeadm control plane) + SQLite (edgecore) | Flannel |

Kubernetes versions are the `serverVersion.gitVersion` values reported by each API server. Every comparison stack ran with its default datastore and CNI.

The tachyk binary has sha256 `3b6c33873b6a196f682182463dc6e80f2b268452bce8ab3ac773f3264fe8909d` in both batches. It was built from commit `f0f46abe3325c7060b3fb6166010e0a13b780142`.

## Methodology

### loadbench

`loadbench` is a Go client in `harness/loadbench`. The binary used for both batches has sha256 `88275ea4dd6e184059958f8974ca4999da7acad1307183c6529141d21bbb9d22`. Each phase that measures throughput runs for 2 s of warmup followed by 10 s of measurement. One iteration runs these phases in order:

1. API read (GET of one ConfigMap), 16 clients and 64 clients.
2. List of 200 ConfigMaps, 16 clients.
3. Write CRUD (create, patch, delete of ConfigMaps), 16 clients and 64 clients.
4. Watch fan-out: 50 watchers on one ConfigMap, 500 updates, 25,000 expected events. Event latency is the time from the timestamp written into the ConfigMap by the update until the watcher reads the event.
5. Pod burst: 80 `registry.k8s.io/pause:3.10` pods from 0 to Ready, then scale down to 0. The pause image is pulled before the measurement.

Each stack ran 3 iterations. Tables report the median of the 3 iterations.

Resource sampling runs on the server during idle and during load, about every 3 seconds during the measured load. It records control-plane RSS and CPU from `ps` for the processes of each stack, and node memory use from `/proc/meminfo` (`MemTotal - MemAvailable`).

Cold bootstrap is timed from the start of the distribution's start command until the API answers `/readyz` with `ok`, and until the node is Ready.

- **Batch 1 (WAN):** loadbench ran on a separate machine and reached the API server through the server's public IP. The network round trip between that machine and the server is included in every latency, and it is the same path for every stack.
- **Batch 2 (local):** loadbench ran on the bare-metal server and reached the API server at `https://127.0.0.1:6443`. No WAN round trip is included. Five local `/healthz` request times were recorded per stack in `local-healthz-rtt-s.txt`.

### kube-burner 2.9.0 (Batch 2 only)

kube-burner 2.9.0 (release asset sha256 `55064eedf80acaf4a39c4e46eadde5307fdf5dbf85242aefe4ea1e7a3bc68176`) ran on the server in local mode, 3 iterations per workload:

- `node-density`: 80 `registry.k8s.io/pause:3.10` pods in one namespace, with the official `podLatency` measurement.
- `api-density`: one ConfigMap, one Secret and one Service in each of 50 namespaces (150 objects), then deletion by label.

Metrics are written by kube-burner's local JSON indexer, so no Prometheus is needed.

### ClusterLoader2 (Batch 2 only)

ClusterLoader2 was built from kubernetes/perf-tests commit `ab827c4dd4b2d39cd0686e16b1332227b23ea855`. It ran on the server in local mode with `--provider=skeleton` and without Prometheus, 3 iterations. The test creates 80 `registry.k8s.io/pause:3.10` pods from one Deployment and gathers `PodStartupLatency` and `SchedulingThroughput`.

## Results: Batch 1 (WAN load generator)

Medians of 3 iterations.

| Metric | tachyk | k3s | k0s | microk8s | rke2 | talos | kubeadm | kubeone |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| API read c=16 ops/s | 190.92 | 177.89 | 172.2 | 179.28 | 177.94 | 177.89 | 181.12 | 181.2 |
| API read c=16 p99 ms | 83.775 | 111.593 | 144.107 | 128.393 | 116.475 | 92.335 | 115.206 | 111.841 |
| API read c=64 ops/s | 756 | 647.61 | 527.78 | 705.76 | 704.9 | 695.14 | 707.2 | 711.37 |
| API read c=64 p99 ms | 86.665 | 171.71 | 228.462 | 132.404 | 121.369 | 101.188 | 127.537 | 117.911 |
| List 200 ConfigMaps c=16 ops/s | 186.68 | 166.25 | 153.51 | 162.31 | 161.58 | 166.94 | 168.32 | 166.22 |
| List 200 ConfigMaps c=16 p99 ms | 88.238 | 112.636 | 147.533 | 193.719 | 140.038 | 108.09 | 126.008 | 125.3 |
| Write CRUD c=16 ops/s | 186.44 | 163.12 | 158.91 | 99.85 | 115.27 | 171.21 | 117.73 | 116.18 |
| Write CRUD c=16 p99 ms | 85.943 | 132.515 | 140.253 | 240.549 | 180.088 | 96.783 | 178.314 | 188.252 |
| Write CRUD c=64 ops/s | 741.83 | 445.61 | 453.37 | 340.93 | 445.48 | 652.76 | 450.49 | 450.92 |
| Write CRUD c=64 p99 ms | 89.684 | 728.539 | 345.124 | 296.859 | 196.593 | 115.26 | 203.144 | 200.891 |
| Watch fan-out events/s | 599.77 | 551.56 | 546.29 | 433.31 | 463 | 548.7 | 471.69 | 470.11 |
| Watch fan-out p50 ms | 83.741 | 89.303 | 91.559 | 117.81 | 102.676 | 91.393 | 100.215 | 100.347 |
| 80-pod burst scheduled s | 0.255 | 3.455 | 3.563 | 3.224 | 3.238 | 3.091 | 3.231 | 3.257 |
| 80-pod burst ready s | 1.398 | 23.202 | 22.382 | 29.848 | 25.296 | 7.175 | 24.871 | 25.067 |
| 80-pod burst pods/s | 57.22 | 2.94 | 3.57 | 2.68 | 3.16 | 11.15 | 3.22 | 3.19 |
| Scale-down 80 to 0 s | 0.176 | 2.948 | 3.018 | 2.954 | 2.794 | 3.92 | 2.773 | 2.843 |
| CP RSS idle MB | 69.13 | 686.6 | 545.12 | 434.62 | 926.51 | 487.33 | 483.23 | 655.92 |
| CP RSS peak MB | 289.01 | 1063.33 | 771.89 | 771.27 | 1334.62 | 799.0 | 730.83 | 920.33 |
| CP peak CPU % | 13.1 | 250.0 | 80.1 | 107.6 | 123.5 | 687.37 | 147.2 | 108.0 |
| Node memory idle MB | 2499.73 | 3128.8 | 3021.1 | 3020.1 | 3798.97 | 3469.67 | 2973.07 | 3343.8 |
| Node memory peak MB | 3031.6 | 4127.7 | 3931.1 | 4908.2 | 4730.8 | 4388.0 | 3890.2 | 4282.3 |
| Cold bootstrap API healthy s | 1.495 | 15.314 | 7.941 | 15.566 | 88.296 | 48.49 | 19.314 | 215.106 |
| Cold bootstrap node Ready s | 3.035 | 16.953 | 42.0 | 17.957 | 140.606 | 76.403 | 35.689 | 217.538 |
| Errors | 0 | 14093 | 0 | 0 | 0 | 0 | 1 | 0 |
| Iterations | 3 | 3 | 3 | 3 | 3 | 3 | 3 | 3 |

## Results: Batch 2 (local load generator)

### loadbench

Medians of 3 iterations.

| Metric | tachyk | k3s | canonical-k8s | k3d | kind | kubekey | kubespray | minikube | kubeedge |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| API read c=16 ops/s | 9566.7 | 1154.81 | 6208.67 | 1070.08 | 6145.99 | 6775.93 | 5978.84 | 6286.4 | 5902.62 |
| API read c=16 p99 ms | 3.169 | 17.041 | 8.537 | 25.817 | 8.745 | 8.885 | 8.846 | 8.095 | 9.161 |
| API read c=64 ops/s | 11250.08 | 962.03 | 10874.99 | 1000.85 | 10560.36 | 11512.15 | 10490.35 | 11283.74 | 8746.36 |
| API read c=64 p99 ms | 7.749 | 85.126 | 20.504 | 116.854 | 20.555 | 20.155 | 20.795 | 19.576 | 21.097 |
| List 200 ConfigMaps c=16 ops/s | 2057.58 | 1013.86 | 1754.76 | 679.43 | 1917.32 | 1811.4 | 1656.95 | 1958.66 | 1782.59 |
| List 200 ConfigMaps c=16 p99 ms | 12.919 | 35.485 | 28.859 | 69.861 | 24.42 | 39.353 | 37.18 | 25.587 | 34.455 |
| Write CRUD c=16 ops/s | 6527.21 | 425.51 | 865.52 | 323.25 | 854.2 | 931.24 | 1016.41 | 1003.15 | 954.18 |
| Write CRUD c=16 p99 ms | 4.116 | 537.04 | 45.049 | 87.519 | 43.882 | 46.339 | 43.381 | 44.437 | 43.162 |
| Write CRUD c=64 ops/s | 6763.58 | 474.47 | 2663.58 | 370.25 | 2613.43 | 3039.31 | 2886.03 | 2791.27 | 2954.39 |
| Write CRUD c=64 p99 ms | 12.102 | 1636.604 | 59.347 | 270.185 | 56.825 | 56.804 | 58.608 | 55.637 | 53.665 |
| Watch fan-out events/s | 61141.52 | 8915.54 | 6138.53 | 3238.03 | 6084.32 | 6103.05 | 6509.59 | 6209.99 | 6758.66 |
| Watch fan-out p50 ms | 126.79 | 5.897 | 6.886 | 16.757 | 7.58 | 7.073 | 6.759 | 7.257 | 6.694 |
| 80-pod burst scheduled s | 0.12 | 3.454 | 3.011 | 3.505 | 2.999 | 2.935 | 2.942 | 2.941 | 3.003 |
| 80-pod burst ready s | 1.309 | 9.38 | 12.301 | 10.703 | 9.414 | 9.562 | 9.501 | 9.347 | 124.664 |
| 80-pod burst pods/s | 61.12 | 8.53 | 6.5 | 7.47 | 8.5 | 8.37 | 8.42 | 8.56 | 0.64 |
| Scale-down 80 to 0 s | 0.013 | 3.077 | 2.635 | 2.98 | 2.824 | 2.711 | 2.587 | 2.858 | 2.619 |
| CP RSS idle MB | 69.43 | 700.6 | 934.48 | 0.0 | 525.87 | 907.2 | 664.97 | 525.37 | 726.14 |
| CP RSS peak MB | 826.61 | 1109.65 | 1935.46 | 0.0 | 1152.31 | 1763.12 | 1359.34 | 1165.64 | 1463.9 |
| CP peak CPU % | 160.0 | 950.0 | 665.5 | 0.0 | 736.6 | 668.9 | 596.7 | 725.7 | 483.8 |
| Node memory idle MB | 2389.3 | 3212.37 | 4829.83 | 3281.17 | 3104.27 | 3872.83 | 3771.43 | 3104.17 | 3691.93 |
| Node memory peak MB | 3645.8 | 4144.4 | 6895.6 | 4342.9 | 4309.6 | 6074.1 | 5194.7 | 4409.4 | 5174.2 |
| Cold bootstrap API healthy s | 1.429 | 14.174 | 73.698 | 30.134 | 55.575 | 125.168 | 423.188 | 103.133 | 15.934 |
| Cold bootstrap node Ready s | 3.537 | 15.886 | 77.898 | 32.178 | 57.796 | 166.47 | 425.067 | 106.917 | 44.662 |
| Errors | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| Iterations | 3 | 3 | 3 | 3 | 3 | 3 | 3 | 3 | 3 |

The KubeEdge column is the dedicated rerun on 2026-12-27, on a separate Scaleway Elastic Metal EM-B212X-SSD server in fr-par-2 that reported the same CPU model as Batch 2 (2x Intel Xeon E5-2640 v3), with the load generator on the server. The first Batch 2 KubeEdge attempt failed during bootstrap and is kept under `results/batch2-local/kubeedge-bootstrap-failed/`. See Caveats.

### kube-burner 2.9.0

| Stack | PodScheduled P50 ms | PodScheduled P99 ms | Ready P50 ms | Ready P99 ms | node-density job elapsed s | node-density failed iterations | api-density create s | api-density delete s | api-density failed iterations |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| tachyk | - | - | - | - | 3.31 | 0 | 0.1 | 0.08 | 0 |
| k3s | 776 | 1302 | 8000 | 9000 | 12.48 | 0 | 1.69 | 1.79 | 0 |
| canonical-k8s | 679 | 702 | 46000 | 60000 | 60.4 | 0 | 0.76 | 0.38 | 0 |
| k3d | 1272 | 1618 | 9000 | 10000 | 12.98 | 0 | 1.85 | 2.5 | 0 |
| kind | 0 | 0 | 9000 | 10000 | 12.41 | 0 | 1.02 | 0.4 | 0 |
| kubekey | 0 | 0 | 8000 | 12000 | 12.45 | 0 | 0.55 | 0.35 | 0 |
| kubespray | 0 | 0 | 8000 | 12000 | 12.39 | 0 | 0.87 | 0.41 | 0 |
| minikube | 0 | 0 | 8000 | 9000 | 10.46 | 0 | 0.95 | 0.31 | 0 |
| kubeedge | 0 | 0 | 66000 | 67000 | 135.42 | 0 | 1.04 | 0.32 | 0 |

An empty cell means kube-burner recorded no pod latency samples for that stack. A `0` is the value kube-burner recorded.

### ClusterLoader2

| Stack | pod_startup P50 ms | pod_startup P90 ms | pod_startup P99 ms | schedule_to_run P50 ms | schedule_to_run P99 ms | Scheduling throughput max pods/s | Wall time s | Exit codes (iter 1,2,3) | Failed iterations |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| tachyk | 905.7 | 1204.87 | 1252.53 | 836.54 | 1119.58 | 80 | 15.47 | 0,0,0 | 0 |
| k3s | 5866.07 | 6608.91 | 7219.97 | 5859.65 | 7214.36 | 33 | 45.44 | 1,1,1 | 3 |
| canonical-k8s | 5190.91 | 7416.66 | 8883.81 | 5180.11 | 8877.0 | 41 | 50.44 | 1,1,1 | 3 |
| k3d | 5913.34 | 6674.51 | 7281.3 | 5902.6 | 7276.66 | 42 | 57.79 | 1,1,1 | 3 |
| kind | 6567.05 | 7006.5 | 7994.32 | 6553.76 | 7965.45 | 42 | 45.45 | 1,1,1 | 3 |
| kubekey | 5158.08 | 6047.0 | 6539.81 | 5146.19 | 6527.16 | 42 | 45.44 | 1,1,1 | 3 |
| kubespray | 5122.41 | 6265.31 | 6687.48 | 5090.53 | 6682.53 | 42 | 45.44 | 1,1,1 | 3 |
| minikube | 6293.92 | 7063.59 | 7602.59 | 6275.5 | 7595.98 | 42 | 45.45 | 1,1,1 | 3 |
| kubeedge | 13497.88 | 65623.71 | 125537.48 | 13489.65 | 125512.76 | 42 | 165.49 | 1,1,1 | 3 |

## Reproducing

Requirements on the harness machine: bash, curl, jq, ssh, scp, python3, sha256sum, Go (to build loadbench and ClusterLoader2), and a Scaleway account with Elastic Metal access.

1. Get the third-party binaries as described in `harness/vendor/README.md`, and build loadbench from `harness/loadbench`.
2. Build or download the tachyk binary under test and check its sha256 against the value above.
3. Configure access:

   ```bash
   cd harness
   cp config.env.example config.env
   # set SCW_PROJECT_ID, SSH_PRIVATE_KEY and TACHYK_BIN in config.env
   export SCW_SECRET_KEY=...   # never write it to config.env
   ```

4. Batch 1 (WAN load generator), sequential on one server:

   ```bash
   ./orchestrate.sh --dry-run
   ./orchestrate.sh --execute
   ```

5. Batch 2 (local load generator, kube-burner and ClusterLoader2):

   ```bash
   ./provision-metal.sh --suffix b2 --execute
   ./batch2.sh --run-dir ../results/my-batch2 --suffix b2
   ```

   To rerun only one stack, pass `--stacks kubeedge` (or any other stack name).

6. Rebuild the tables:

   ```bash
   python3 tools/make_tables.py
   ```

`orchestrate.sh --execute` and `batch2.sh` delete the benchmark servers they created when they exit, and `cleanup-metal.sh --execute` removes any remaining servers named `bench-metal-*`. Check your Scaleway project afterwards to confirm that no server is left.

Single steps can also be run by hand against an existing server: `stacks/<stack>.sh prepare`, `stacks/<stack>.sh bootstrap`, then `run-bench.sh` (WAN), `run-loadbench-local.sh` (local), `run-kube-burner.sh` and `run-clusterloader2.sh`.

## Caveats and limitations

- **Watch fan-out throughput and latency.** In Batch 2, tachyk delivered a median 61,141.52 watch events/s, compared with 3,238.03 to 8,915.54 events/s for the other stacks. Its median watch p50 latency was 126.79 ms, while the other stacks measured 5.897 ms to 16.757 ms. tachyk therefore delivered more events per second, but each event reached the watchers later. The three tachyk iterations measured 50,804.39 events/s at 169.171 ms, 64,532.49 events/s at 108.465 ms and 61,141.52 events/s at 126.79 ms. In Batch 1, where the WAN round trip dominates latency, tachyk had both the highest watch throughput (599.77 events/s) and the lowest watch p50 latency (83.741 ms).
- **k3d control-plane memory and CPU.** The Batch 2 table shows 0.0 MB idle and peak control-plane RSS and 0.0% peak CPU for k3d. This is not a real zero. k3d runs k3s inside a Docker container, and the host sampler looks for a process named `k3s-server`. Every k3d sample recorded `cp_rss_mb: 0.0` and an empty `procs` map. Node memory, which is measured for the whole server, was recorded normally (3,281.17 MB idle, 4,342.9 MB peak).
- **Kubernetes versions differ.** The comparison stacks ran Kubernetes v1.35.5 (k3d), v1.36.4 (Kubespray), v1.36.8 (Canonical Kubernetes), v1.37.0 (kind, Minikube, KubeKey), v1.37.4 (k3s, k0s, MicroK8s, RKE2, KubeOne) and v1.38.0 (kubeadm, Talos). tachyk reports v1.38.0-tachyk. Results reflect each distribution as installed, not one identical Kubernetes version.
- **tachyk version string.** The tachyk binary reports `tachyk 0.3.0` because the crate version had not been bumped, while the run metadata records `tachyk v0.4.0-prep f0f46ab`. The binary sha256 identifies the exact build.
- **ClusterLoader2 exit code 1.** ClusterLoader2 checks PodStartupLatency against a 5 s threshold. All 3 iterations of every comparison stack in Batch 2 ended with exit code 1 because of this threshold, and the batch recorded them as `completed-with-errors`. The measurements were still written and are reported here. All 3 tachyk iterations exited with 0.
- **kube-burner pod latency on tachyk.** kube-burner recorded no pod latency samples for tachyk (`empty document list in podLatencyMeasurement-node-density`), so the tachyk latency cells are empty. The node-density job elapsed time was recorded: median 3.31 s.
- **kube-burner PodScheduled 0 ms.** kind, KubeKey, Kubespray, Minikube and KubeEdge show PodScheduled P50 and P99 of 0 ms. These are the values kube-burner recorded.
- **KubeEdge.** The first Batch 2 KubeEdge attempt failed during bootstrap at 02:54 CET on 2026-12-27. Its `bootstrap.log` is empty, so the cause is not recorded. Those two status files are in `results/batch2-local/kubeedge-bootstrap-failed/`. A dedicated rerun later on 2026-12-27 completed loadbench 3/3 and kube-burner 6/6. Its ClusterLoader2 runs failed the 5 s pod-startup SLO in all 3 iterations, the same way as the other comparison stacks. The rerun results are in `results/batch2-local/kubeedge/` and in the Batch 2 tables. KubeEdge registers a cloud node and a co-located edge node on the same server. After the suites, the edge node's Flannel pod and `edge-eclipse-mosquitto` were in CrashLoopBackOff. The median 80-pod burst ready time was 124.664 s.
- **Batch 1 errors.** k3s recorded 14,093 errors in Batch 1, all in iteration 2, where several phases returned no successful requests and the pod burst failed with `namespaces "bench-pods" not found`. Because the tables use the median of 3 iterations, the failed iteration does not set the median. kubeadm recorded 1 watch error in iteration 3 and delivered 22,450 of 25,000 events in that iteration. The Batch 2 k3s rerun recorded 0 errors.
- **Single node.** All results are from one node. They do not describe multi-node scheduling, cross-node pod networking or control-plane high availability.
- **Cold bootstrap scope.** Bootstrap timers start at each stack's own start command and include different work. For example, KubeOne includes package installation, kubeadm init and Canal, and Kubespray includes the full Ansible playbook. The Talos timer excludes writing the Talos image to disk. The k0s Batch 1 bootstrap times were reconstructed from server logs.
- **Different servers per batch.** See Hardware. Batch 1 and Batch 2 ran on different physical servers with different CPU models and different load generator placement.

## Data hygiene

Server public IP addresses, server IDs, the uploaded SSH key ID and host machine identifiers were replaced with placeholders (`SERVER_PUBLIC_IP`, `SERVER_ID`, `SSH_KEY_ID`, `MACHINE_ID`, `SYSTEM_UUID`, `BOOT_ID`). Kubeconfigs, client certificates, client keys and tokens are not included. No measurement value was changed.

## License

Apache License 2.0. See `LICENSE`.
