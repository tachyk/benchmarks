# ClusterLoader2 results: k3s

- ClusterLoader2: kubernetes/perf-tests ab827c4dd4b2d39cd0686e16b1332227b23ea855
- load generator mode: local

## Pod startup latency (ms) and scheduling throughput (pods/s)

| Iteration | pod_startup P50 | pod_startup P90 | pod_startup P99 | schedule_to_run P50 | schedule_to_run P99 | Throughput P50 | Throughput max | Wall time (s) | Errors |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1 | 5866.07 | 6810.17 | 7268.82 | 5859.65 | 7259.06 | 0 | 38 | 45.44 | clusterloader2 exit code 1 |
| 2 | 5439 | 6608.91 | 7219.97 | 5435.87 | 7214.36 | 0 | 33 | 45.47 | clusterloader2 exit code 1 |
| 3 | 5923.99 | 6462.84 | 6773.1 | 5917.29 | 6766.02 | 0 | 32 | 45.42 | clusterloader2 exit code 1 |
| median | 5866.07 | 6608.91 | 7219.97 | 5859.65 | 7214.36 | 0 | 33 | 45.44 | 3 failed |
