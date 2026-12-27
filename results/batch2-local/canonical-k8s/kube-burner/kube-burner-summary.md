# kube-burner results: canonical-k8s

- kube-burner: 2.9.0
- load generator mode: local

## node-density (pod startup latency, ms)

| Iteration | PodScheduled P50 | PodScheduled P99 | ContainersReady P50 | ContainersReady P99 | Ready P50 | Ready P95 | Ready P99 | Job elapsed (s) | Errors |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1 | 94 | 165 | 17000 | 44000 | 17000 | 43000 | 44000 | 45.52 | 0 |
| 2 | 950 | 990 | 48000 | 60500 | 48000 | 60000 | 60500 | 61.41 | 0 |
| 3 | 679 | 702 | 46000 | 60000 | 46000 | 58000 | 60000 | 60.4 | 0 |
| median | 679 | 702 | 46000 | 60000 | 46000 | 58000 | 60000 | 60.4 | 0 failed |

## api-density (ConfigMaps, Secrets and Services)

| Iteration | Create elapsed (s) | Delete elapsed (s) | Wall time (s) | Errors |
|---:|---:|---:|---:|---|
| 1 | 0.92 | 0.37 | 13.86 | 0 |
| 2 | 0.54 | 0.39 | 9.6 | 0 |
| 3 | 0.76 | 0.38 | 10.53 | 0 |
| median | 0.76 | 0.38 | 10.53 | 0 failed |
