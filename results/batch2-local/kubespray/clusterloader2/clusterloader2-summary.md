# ClusterLoader2 results: kubespray

- ClusterLoader2: kubernetes/perf-tests ab827c4dd4b2d39cd0686e16b1332227b23ea855
- load generator mode: local

## Pod startup latency (ms) and scheduling throughput (pods/s)

| Iteration | pod_startup P50 | pod_startup P90 | pod_startup P99 | schedule_to_run P50 | schedule_to_run P99 | Throughput P50 | Throughput max | Wall time (s) | Errors |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1 | 4641.83 | 5882.88 | 6280.64 | 4634.28 | 6263.7 | 0 | 40 | 45.48 | clusterloader2 exit code 1 |
| 2 | 5122.41 | 6330.98 | 6858.85 | 5090.53 | 6837.14 | 0 | 42 | 45.44 | clusterloader2 exit code 1 |
| 3 | 5311.43 | 6265.31 | 6687.48 | 5291.92 | 6682.53 | 0 | 42 | 45.44 | clusterloader2 exit code 1 |
| median | 5122.41 | 6265.31 | 6687.48 | 5090.53 | 6682.53 | 0 | 42 | 45.44 | 3 failed |
