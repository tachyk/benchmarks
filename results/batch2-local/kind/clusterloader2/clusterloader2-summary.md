# ClusterLoader2 results: kind

- ClusterLoader2: kubernetes/perf-tests ab827c4dd4b2d39cd0686e16b1332227b23ea855
- load generator mode: local

## Pod startup latency (ms) and scheduling throughput (pods/s)

| Iteration | pod_startup P50 | pod_startup P90 | pod_startup P99 | schedule_to_run P50 | schedule_to_run P99 | Throughput P50 | Throughput max | Wall time (s) | Errors |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1 | 6567.05 | 6962.03 | 7994.32 | 6553.76 | 7965.45 | 0 | 42 | 45.45 | clusterloader2 exit code 1 |
| 2 | 6384.91 | 7006.5 | 7625.76 | 6365.61 | 7612.35 | 0 | 42 | 45.46 | clusterloader2 exit code 1 |
| 3 | 7475.45 | 8188.29 | 8709.69 | 7466.71 | 8692.92 | 0 | 43 | 45.45 | clusterloader2 exit code 1 |
| median | 6567.05 | 7006.5 | 7994.32 | 6553.76 | 7965.45 | 0 | 42 | 45.45 | 3 failed |
