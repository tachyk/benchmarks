# canonical-k8s

iterations: 3 / 3
errors_total: 0

| metric | median |
|---|---:|
| api_read_c16.ops_per_s | 6208.67 |
| api_read_c16.p99_ms | 8.537 |
| api_read_c64.ops_per_s | 10874.99 |
| api_read_c64.p99_ms | 20.504 |
| api_list_200_c16.ops_per_s | 1754.76 |
| api_list_200_c16.p99_ms | 28.859 |
| api_write_c16.ops_per_s | 865.52 |
| api_write_c16.p99_ms | 45.049 |
| api_write_c64.ops_per_s | 2663.58 |
| api_write_c64.p99_ms | 59.347 |
| watch_fanout.events_per_s | 6138.53 |
| watch_fanout.p50_ms | 6.886 |
| pod_burst.all_scheduled_s | 3.011 |
| pod_burst.all_ready_s | 12.301 |
| pod_burst.pods_per_s | 6.5 |
| pod_burst.scale_down_s | 2.635 |

- idle_cp_rss_mb: 934.48
- peak_cp_rss_mb: 1935.46
- peak_cp_cpu_pct: 665.5
- idle_node_mem_used_mb: 4829.83
- peak_node_mem_used_mb: 6895.6
- idle_sample_count: 3
- load_sample_count: 83
- bootstrap.api_healthy_s: 73.698
- bootstrap.nodes_ready_s: 77.898
- bootstrap.note: k8s bootstrap + k8s status --wait-ready
