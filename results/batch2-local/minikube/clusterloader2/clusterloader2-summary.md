# ClusterLoader2 results: minikube

- ClusterLoader2: kubernetes/perf-tests ab827c4dd4b2d39cd0686e16b1332227b23ea855
- load generator mode: local

## Pod startup latency (ms) and scheduling throughput (pods/s)

| Iteration | pod_startup P50 | pod_startup P90 | pod_startup P99 | schedule_to_run P50 | schedule_to_run P99 | Throughput P50 | Throughput max | Wall time (s) | Errors |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1 | 6059.33 | 7063.59 | 7329.22 | 6047.08 | 7321.53 | 0 | 42 | 45.44 | clusterloader2 exit code 1 |
| 2 | 6293.92 | 6988.07 | 7602.59 | 6275.5 | 7595.98 | 0 | 42 | 45.45 | clusterloader2 exit code 1 |
| 3 | 6316.1 | 7128.05 | 8116.79 | 6306.57 | 8104.38 | 0 | 42 | 45.46 | clusterloader2 exit code 1 |
| median | 6293.92 | 7063.59 | 7602.59 | 6275.5 | 7595.98 | 0 | 42 | 45.45 | 3 failed |
