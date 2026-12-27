# kube-burner results: kubeedge

- kube-burner: 2.9.0
- load generator mode: local

## node-density (pod startup latency, ms)

| Iteration | PodScheduled P50 | PodScheduled P99 | ContainersReady P50 | ContainersReady P99 | Ready P50 | Ready P95 | Ready P99 | Job elapsed (s) | Errors |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1 | 0 | 0 | 65000 | 66000 | 65000 | 66000 | 66000 | 130.39 | 0 |
| 2 | 0 | 0 | 67000 | 68000 | 67000 | 68000 | 68000 | 135.42 | 0 |
| 3 | 0 | 0 | 66000 | 67000 | 66000 | 67000 | 67000 | 136.42 | 0 |
| median | 0 | 0 | 66000 | 67000 | 66000 | 67000 | 67000 | 135.42 | 0 failed |

## api-density (ConfigMaps, Secrets and Services)

| Iteration | Create elapsed (s) | Delete elapsed (s) | Wall time (s) | Errors |
|---:|---:|---:|---:|---|
| 1 | 1.16 | 0.32 | 13.99 | 0 |
| 2 | 1.04 | 0.34 | 10.89 | 0 |
| 3 | 0.85 | 0.31 | 10.7 | 0 |
| median | 1.04 | 0.32 | 10.89 | 0 failed |
