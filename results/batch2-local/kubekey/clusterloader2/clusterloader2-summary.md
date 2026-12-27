# ClusterLoader2 results: kubekey

- ClusterLoader2: kubernetes/perf-tests ab827c4dd4b2d39cd0686e16b1332227b23ea855
- load generator mode: local

## Pod startup latency (ms) and scheduling throughput (pods/s)

| Iteration | pod_startup P50 | pod_startup P90 | pod_startup P99 | schedule_to_run P50 | schedule_to_run P99 | Throughput P50 | Throughput max | Wall time (s) | Errors |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1 | 5128.3 | 6411.2 | 6823.33 | 5118.4 | 6796.66 | 0 | 43 | 45.44 | clusterloader2 exit code 1 |
| 2 | 5217.47 | 6047 | 6539.81 | 5212.83 | 6527.16 | 0 | 42 | 45.42 | clusterloader2 exit code 1 |
| 3 | 5158.08 | 6017.59 | 6398.81 | 5146.19 | 6380.21 | 0 | 42 | 45.48 | clusterloader2 exit code 1 |
| median | 5158.08 | 6047 | 6539.81 | 5146.19 | 6527.16 | 0 | 42 | 45.44 | 3 failed |
