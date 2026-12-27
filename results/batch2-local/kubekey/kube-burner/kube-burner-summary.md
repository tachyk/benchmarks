# kube-burner results: kubekey

- kube-burner: 2.9.0
- load generator mode: local

## node-density (pod startup latency, ms)

| Iteration | PodScheduled P50 | PodScheduled P99 | ContainersReady P50 | ContainersReady P99 | Ready P50 | Ready P95 | Ready P99 | Job elapsed (s) | Errors |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1 | 0 | 0 | 5000 | 9000 | 5000 | 9000 | 9000 | 10.4 | 0 |
| 2 | 0 | 0 | 8000 | 12000 | 8000 | 12000 | 12000 | 12.45 | 0 |
| 3 | 0 | 0 | 9000 | 12000 | 9000 | 12000 | 12000 | 13.4 | 0 |
| median | 0 | 0 | 8000 | 12000 | 8000 | 12000 | 12000 | 12.45 | 0 failed |

## api-density (ConfigMaps, Secrets and Services)

| Iteration | Create elapsed (s) | Delete elapsed (s) | Wall time (s) | Errors |
|---:|---:|---:|---:|---|
| 1 | 1 | 0.35 | 15.22 | 0 |
| 2 | 0.55 | 0.55 | 10.76 | 0 |
| 3 | 0.38 | 0.33 | 10.13 | 0 |
| median | 0.55 | 0.35 | 10.76 | 0 failed |
