# kube-burner results: k3s

- kube-burner: 2.9.0
- load generator mode: local

## node-density (pod startup latency, ms)

| Iteration | PodScheduled P50 | PodScheduled P99 | ContainersReady P50 | ContainersReady P99 | Ready P50 | Ready P95 | Ready P99 | Job elapsed (s) | Errors |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1 | 924 | 1568 | 8000 | 8000 | 8000 | 8000 | 8000 | 10.2 | 0 |
| 2 | 764 | 1302 | 8000 | 9000 | 8000 | 9000 | 9000 | 12.48 | 0 |
| 3 | 776 | 1286 | 9000 | 9000 | 9000 | 9000 | 9000 | 12.61 | 0 |
| median | 776 | 1302 | 8000 | 9000 | 8000 | 9000 | 9000 | 12.48 | 0 failed |

## api-density (ConfigMaps, Secrets and Services)

| Iteration | Create elapsed (s) | Delete elapsed (s) | Wall time (s) | Errors |
|---:|---:|---:|---:|---|
| 1 | 0.89 | 1.48 | 17.71 | 0 |
| 2 | 1.74 | 1.79 | 17.93 | 0 |
| 3 | 1.69 | 1.84 | 17.96 | 0 |
| median | 1.69 | 1.79 | 17.93 | 0 failed |
