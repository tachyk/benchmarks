# ClusterLoader2 results: canonical-k8s

- ClusterLoader2: kubernetes/perf-tests ab827c4dd4b2d39cd0686e16b1332227b23ea855
- load generator mode: local

## Pod startup latency (ms) and scheduling throughput (pods/s)

| Iteration | pod_startup P50 | pod_startup P90 | pod_startup P99 | schedule_to_run P50 | schedule_to_run P99 | Throughput P50 | Throughput max | Wall time (s) | Errors |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1 | 5302.39 | 7416.66 | 8883.81 | 5293.12 | 8877 | 0 | 42 | 50.44 | clusterloader2 exit code 1 |
| 2 | 5190.91 | 7239.67 | 7948.39 | 5180.11 | 7943.95 | 0 | 41 | 45.44 | clusterloader2 exit code 1 |
| 3 | 4966.38 | 8695.41 | 9525.77 | 4961.84 | 9517.58 | 0 | 41 | 50.44 | clusterloader2 exit code 1 |
| median | 5190.91 | 7416.66 | 8883.81 | 5180.11 | 8877 | 0 | 41 | 50.44 | 3 failed |
