# kubeadm

iterations: 3 / 3
errors_total: 1

| metric | median |
|---|---:|
| api_read_c16.ops_per_s | 181.12 |
| api_read_c16.p99_ms | 115.206 |
| api_read_c64.ops_per_s | 707.2 |
| api_read_c64.p99_ms | 127.537 |
| api_list_200_c16.ops_per_s | 168.32 |
| api_list_200_c16.p99_ms | 126.008 |
| api_write_c16.ops_per_s | 117.73 |
| api_write_c16.p99_ms | 178.314 |
| api_write_c64.ops_per_s | 450.49 |
| api_write_c64.p99_ms | 203.144 |
| watch_fanout.events_per_s | 471.69 |
| watch_fanout.p50_ms | 100.215 |
| pod_burst.all_scheduled_s | 3.231 |
| pod_burst.all_ready_s | 24.871 |
| pod_burst.pods_per_s | 3.22 |
| pod_burst.scale_down_s | 2.773 |

- idle_cp_rss_mb: 483.23
- peak_cp_rss_mb: 730.83
- peak_cp_cpu_pct: 147.2
- idle_node_mem_used_mb: 2973.07
- peak_node_mem_used_mb: 3890.2
- idle_sample_count: 3
- load_sample_count: 147
- bootstrap.api_healthy_s: 19.314
- bootstrap.nodes_ready_s: 35.689
- bootstrap.note: includes Flannel apply and control-plane untaint
