# ClusterLoader2 results: k3d

- ClusterLoader2: kubernetes/perf-tests ab827c4dd4b2d39cd0686e16b1332227b23ea855
- load generator mode: local

## Pod startup latency (ms) and scheduling throughput (pods/s)

| Iteration | pod_startup P50 | pod_startup P90 | pod_startup P99 | schedule_to_run P50 | schedule_to_run P99 | Throughput P50 | Throughput max | Wall time (s) | Errors |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1 | 6078.55 | 6784.95 | 7281.3 | 6073.76 | 7276.66 | 0 | 43 | 57.01 | clusterloader2 exit code 1 |
| 2 | 4906.82 | 5794.29 | 6392.45 | 4874.94 | 6385.73 | 0 | 42 | 57.79 | clusterloader2 exit code 1 |
| 3 | 5913.34 | 6674.51 | 7425.6 | 5902.6 | 7360.09 | 0 | 29 | 62.41 | clusterloader2 exit code 1 |
| median | 5913.34 | 6674.51 | 7281.3 | 5902.6 | 7276.66 | 0 | 42 | 57.79 | 3 failed |
