# kind

iterations: 3 / 3
errors_total: 0

| metric | median |
|---|---:|
| api_read_c16.ops_per_s | 6145.99 |
| api_read_c16.p99_ms | 8.745 |
| api_read_c64.ops_per_s | 10560.36 |
| api_read_c64.p99_ms | 20.555 |
| api_list_200_c16.ops_per_s | 1917.32 |
| api_list_200_c16.p99_ms | 24.42 |
| api_write_c16.ops_per_s | 854.2 |
| api_write_c16.p99_ms | 43.882 |
| api_write_c64.ops_per_s | 2613.43 |
| api_write_c64.p99_ms | 56.825 |
| watch_fanout.events_per_s | 6084.32 |
| watch_fanout.p50_ms | 7.58 |
| pod_burst.all_scheduled_s | 2.999 |
| pod_burst.all_ready_s | 9.414 |
| pod_burst.pods_per_s | 8.5 |
| pod_burst.scale_down_s | 2.824 |

- idle_cp_rss_mb: 525.87
- peak_cp_rss_mb: 1152.31
- peak_cp_cpu_pct: 736.6
- idle_node_mem_used_mb: 3104.27
- peak_node_mem_used_mb: 4309.6
- idle_sample_count: 3
- load_sample_count: 81
- bootstrap.api_healthy_s: 55.575
- bootstrap.nodes_ready_s: 57.796
- bootstrap.note: kind create cluster --wait 5m (Docker)
