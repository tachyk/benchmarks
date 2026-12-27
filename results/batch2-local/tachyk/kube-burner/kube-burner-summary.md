# kube-burner results: tachyk

- kube-burner: 2.9.0
- load generator mode: local

## node-density (pod startup latency, ms)

| Iteration | PodScheduled P50 | PodScheduled P99 | ContainersReady P50 | ContainersReady P99 | Ready P50 | Ready P95 | Ready P99 | Job elapsed (s) | Errors |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1 | - | - | - | - | - | - | - | 1.33 | 0 |
| 2 | - | - | - | - | - | - | - | 3.31 | 0 |
| 3 | - | - | - | - | - | - | - | 3.32 | 0 |
| median | - | - | - | - | - | - | - | 3.31 | 0 failed |

## api-density (ConfigMaps, Secrets and Services)

| Iteration | Create elapsed (s) | Delete elapsed (s) | Wall time (s) | Errors |
|---:|---:|---:|---:|---|
| 1 | 0.09 | 0.07 | 0.28 | 0 |
| 2 | 0.1 | 0.08 | 0.31 | 0 |
| 3 | 0.11 | 0.09 | 0.34 | 0 |
| median | 0.1 | 0.08 | 0.31 | 0 failed |
