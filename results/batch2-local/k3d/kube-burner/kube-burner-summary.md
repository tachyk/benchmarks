# kube-burner results: k3d

- kube-burner: 2.9.0
- load generator mode: local

## node-density (pod startup latency, ms)

| Iteration | PodScheduled P50 | PodScheduled P99 | ContainersReady P50 | ContainersReady P99 | Ready P50 | Ready P95 | Ready P99 | Job elapsed (s) | Errors |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1 | 1771 | 1977 | 9000 | 11000 | 9000 | 11000 | 11000 | 12.31 | 0 |
| 2 | 1243 | 1468 | 10000 | 10000 | 10000 | 10000 | 10000 | 12.98 | 0 |
| 3 | 1272 | 1618 | 9000 | 10000 | 9000 | 10000 | 10000 | 13.35 | 0 |
| median | 1272 | 1618 | 9000 | 10000 | 9000 | 10000 | 10000 | 12.98 | 0 failed |

## api-density (ConfigMaps, Secrets and Services)

| Iteration | Create elapsed (s) | Delete elapsed (s) | Wall time (s) | Errors |
|---:|---:|---:|---:|---|
| 1 | 2.91 | 3.67 | 120.55 | 0 |
| 2 | 1.82 | 2.38 | 138.9 | 0 |
| 3 | 1.85 | 2.5 | 126.02 | 0 |
| median | 1.85 | 2.5 | 126.02 | 0 failed |
