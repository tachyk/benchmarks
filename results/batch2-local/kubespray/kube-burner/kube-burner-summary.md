# kube-burner results: kubespray

- kube-burner: 2.9.0
- load generator mode: local

## node-density (pod startup latency, ms)

| Iteration | PodScheduled P50 | PodScheduled P99 | ContainersReady P50 | ContainersReady P99 | Ready P50 | Ready P95 | Ready P99 | Job elapsed (s) | Errors |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1 | 0 | 0 | 5000 | 9000 | 5000 | 9000 | 9000 | 10.36 | 0 |
| 2 | 0 | 0 | 8000 | 12000 | 8000 | 12000 | 12000 | 13.41 | 0 |
| 3 | 0 | 0 | 8000 | 12000 | 8000 | 12000 | 12000 | 12.39 | 0 |
| median | 0 | 0 | 8000 | 12000 | 8000 | 12000 | 12000 | 12.39 | 0 failed |

## api-density (ConfigMaps, Secrets and Services)

| Iteration | Create elapsed (s) | Delete elapsed (s) | Wall time (s) | Errors |
|---:|---:|---:|---:|---|
| 1 | 0.92 | 0.43 | 13.05 | 0 |
| 2 | 0.45 | 0.38 | 9.3 | 0 |
| 3 | 0.87 | 0.41 | 10.91 | 0 |
| median | 0.87 | 0.41 | 10.91 | 0 failed |
