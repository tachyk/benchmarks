# talos

iterations: 3 / 3
errors_total: 0

| metric | median |
|---|---:|
| api_read_c16.ops_per_s | 177.89 |
| api_read_c16.p99_ms | 92.335 |
| api_read_c64.ops_per_s | 695.14 |
| api_read_c64.p99_ms | 101.188 |
| api_list_200_c16.ops_per_s | 166.94 |
| api_list_200_c16.p99_ms | 108.09 |
| api_write_c16.ops_per_s | 171.21 |
| api_write_c16.p99_ms | 96.783 |
| api_write_c64.ops_per_s | 652.76 |
| api_write_c64.p99_ms | 115.26 |
| watch_fanout.events_per_s | 548.7 |
| watch_fanout.p50_ms | 91.393 |
| pod_burst.all_scheduled_s | 3.091 |
| pod_burst.all_ready_s | 7.175 |
| pod_burst.pods_per_s | 11.15 |
| pod_burst.scale_down_s | 3.92 |

- idle_cp_rss_mb: 487.33
- peak_cp_rss_mb: 799.0
- peak_cp_cpu_pct: 687.37
- idle_node_mem_used_mb: 3469.67
- peak_node_mem_used_mb: 4388.0
- idle_sample_count: 3
- load_sample_count: 269
- bootstrap.api_healthy_s: 48.49
- bootstrap.nodes_ready_s: 76.403
- bootstrap.note: apply-config + bootstrap to 1 Ready node; image flash is outside the timer
