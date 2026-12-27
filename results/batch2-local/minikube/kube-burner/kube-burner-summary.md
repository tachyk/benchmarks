# kube-burner results: minikube

- kube-burner: 2.9.0
- load generator mode: local

## node-density (pod startup latency, ms)

| Iteration | PodScheduled P50 | PodScheduled P99 | ContainersReady P50 | ContainersReady P99 | Ready P50 | Ready P95 | Ready P99 | Job elapsed (s) | Errors |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1 | 0 | 0 | 9000 | 10000 | 9000 | 10000 | 10000 | 10.42 | 0 |
| 2 | 0 | 0 | 8000 | 9000 | 8000 | 9000 | 9000 | 10.48 | 0 |
| 3 | 0 | 0 | 7000 | 8000 | 7000 | 8000 | 8000 | 10.46 | 0 |
| median | 0 | 0 | 8000 | 9000 | 8000 | 9000 | 9000 | 10.46 | 0 failed |

## api-density (ConfigMaps, Secrets and Services)

| Iteration | Create elapsed (s) | Delete elapsed (s) | Wall time (s) | Errors |
|---:|---:|---:|---:|---|
| 1 | 0.95 | 0.31 | 12.87 | 0 |
| 2 | 0.66 | 0.38 | 9.65 | 0 |
| 3 | 1.04 | 0.3 | 11.08 | 0 |
| median | 0.95 | 0.31 | 11.08 | 0 failed |
