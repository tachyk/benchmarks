# k3d

iterations: 3 / 3
errors_total: 0

| metric | median |
|---|---:|
| api_read_c16.ops_per_s | 1070.08 |
| api_read_c16.p99_ms | 25.817 |
| api_read_c64.ops_per_s | 1000.85 |
| api_read_c64.p99_ms | 116.854 |
| api_list_200_c16.ops_per_s | 679.43 |
| api_list_200_c16.p99_ms | 69.861 |
| api_write_c16.ops_per_s | 323.25 |
| api_write_c16.p99_ms | 87.519 |
| api_write_c64.ops_per_s | 370.25 |
| api_write_c64.p99_ms | 270.185 |
| watch_fanout.events_per_s | 3238.03 |
| watch_fanout.p50_ms | 16.757 |
| pod_burst.all_scheduled_s | 3.505 |
| pod_burst.all_ready_s | 10.703 |
| pod_burst.pods_per_s | 7.47 |
| pod_burst.scale_down_s | 2.98 |

- idle_cp_rss_mb: 0.0
- peak_cp_rss_mb: 0.0
- peak_cp_cpu_pct: 0.0
- idle_node_mem_used_mb: 3281.17
- peak_node_mem_used_mb: 4342.9
- idle_sample_count: 3
- load_sample_count: 87
- bootstrap.api_healthy_s: 30.134
- bootstrap.nodes_ready_s: 32.178
- bootstrap.note: k3d cluster create --wait (k3s in Docker)
