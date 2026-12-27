# microk8s

iterations: 3 / 3
errors_total: 0

| metric | median |
|---|---:|
| api_read_c16.ops_per_s | 179.28 |
| api_read_c16.p99_ms | 128.393 |
| api_read_c64.ops_per_s | 705.76 |
| api_read_c64.p99_ms | 132.404 |
| api_list_200_c16.ops_per_s | 162.31 |
| api_list_200_c16.p99_ms | 193.719 |
| api_write_c16.ops_per_s | 99.85 |
| api_write_c16.p99_ms | 240.549 |
| api_write_c64.ops_per_s | 340.93 |
| api_write_c64.p99_ms | 296.859 |
| watch_fanout.events_per_s | 433.31 |
| watch_fanout.p50_ms | 117.81 |
| pod_burst.all_scheduled_s | 3.224 |
| pod_burst.all_ready_s | 29.848 |
| pod_burst.pods_per_s | 2.68 |
| pod_burst.scale_down_s | 2.954 |

- idle_cp_rss_mb: 434.62
- peak_cp_rss_mb: 771.27
- peak_cp_cpu_pct: 107.6
- idle_node_mem_used_mb: 3020.1
- peak_node_mem_used_mb: 4908.2
- idle_sample_count: 3
- load_sample_count: 157
- bootstrap.api_healthy_s: 15.566
- bootstrap.nodes_ready_s: 17.957
- bootstrap.note: microk8s start + status --wait-ready
