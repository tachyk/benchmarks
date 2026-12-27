# ClusterLoader2 results: tachyk

- ClusterLoader2: kubernetes/perf-tests ab827c4dd4b2d39cd0686e16b1332227b23ea855
- load generator mode: local

## Pod startup latency (ms) and scheduling throughput (pods/s)

| Iteration | pod_startup P50 | pod_startup P90 | pod_startup P99 | schedule_to_run P50 | schedule_to_run P99 | Throughput P50 | Throughput max | Wall time (s) | Errors |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1 | 877.94 | 1192.57 | 1223.56 | 807.27 | 1111.11 | 0 | 80 | 15.46 | 0 |
| 2 | 927.95 | 1254.43 | 1280.79 | 856.43 | 1167.25 | 0 | 80 | 15.47 | 0 |
| 3 | 905.7 | 1204.87 | 1252.53 | 836.54 | 1119.58 | 0 | 80 | 15.47 | 0 |
| median | 905.7 | 1204.87 | 1252.53 | 836.54 | 1119.58 | 0 | 80 | 15.47 | 0 failed |
