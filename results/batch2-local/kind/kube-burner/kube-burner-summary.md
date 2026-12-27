# kube-burner results: kind

- kube-burner: 2.9.0
- load generator mode: local

## node-density (pod startup latency, ms)

| Iteration | PodScheduled P50 | PodScheduled P99 | ContainersReady P50 | ContainersReady P99 | Ready P50 | Ready P95 | Ready P99 | Job elapsed (s) | Errors |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1 | 0 | 0 | 9000 | 10000 | 9000 | 10000 | 10000 | 11.41 | 0 |
| 2 | 0 | 0 | 11000 | 11000 | 11000 | 11000 | 11000 | 12.53 | 0 |
| 3 | 0 | 0 | 8000 | 9000 | 8000 | 9000 | 9000 | 12.41 | 0 |
| median | 0 | 0 | 9000 | 10000 | 9000 | 10000 | 10000 | 12.41 | 0 failed |

## api-density (ConfigMaps, Secrets and Services)

| Iteration | Create elapsed (s) | Delete elapsed (s) | Wall time (s) | Errors |
|---:|---:|---:|---:|---|
| 1 | 1.02 | 0.36 | 13.02 | 0 |
| 2 | 1.02 | 0.43 | 10 | 0 |
| 3 | 1.01 | 0.4 | 11.14 | 0 |
| median | 1.02 | 0.4 | 11.14 | 0 failed |
