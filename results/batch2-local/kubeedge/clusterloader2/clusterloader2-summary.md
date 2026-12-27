# ClusterLoader2 results: kubeedge

- ClusterLoader2: kubernetes/perf-tests ab827c4dd4b2d39cd0686e16b1332227b23ea855
- load generator mode: local

## Pod startup latency (ms) and scheduling throughput (pods/s)

| Iteration | pod_startup P50 | pod_startup P90 | pod_startup P99 | schedule_to_run P50 | schedule_to_run P99 | Throughput P50 | Throughput max | Wall time (s) | Errors |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1 | 13497.88 | 65236.41 | 125537.48 | 13489.65 | 125512.76 | 0 | 42 | 165.49 | clusterloader2 exit code 1 |
| 2 | 63942.76 | 66377.42 | 125693.19 | 63927.79 | 125688.43 | 0 | 42 | 165.48 | clusterloader2 exit code 1 |
| 3 | 12262.08 | 65623.71 | 125277.82 | 12242.32 | 125270.38 | 0 | 42 | 225.55 | clusterloader2 exit code 1 |
| median | 13497.88 | 65623.71 | 125537.48 | 13489.65 | 125512.76 | 0 | 42 | 165.49 | 3 failed |
