# kubeedge

iterations: 3 / 3
errors_total: 0

| metric | median |
|---|---:|
| api_read_c16.ops_per_s | 5902.62 |
| api_read_c16.p99_ms | 9.161 |
| api_read_c64.ops_per_s | 8746.36 |
| api_read_c64.p99_ms | 21.097 |
| api_list_200_c16.ops_per_s | 1782.59 |
| api_list_200_c16.p99_ms | 34.455 |
| api_write_c16.ops_per_s | 954.18 |
| api_write_c16.p99_ms | 43.162 |
| api_write_c64.ops_per_s | 2954.39 |
| api_write_c64.p99_ms | 53.665 |
| watch_fanout.events_per_s | 6758.66 |
| watch_fanout.p50_ms | 6.694 |
| pod_burst.all_scheduled_s | 3.003 |
| pod_burst.all_ready_s | 124.664 |
| pod_burst.pods_per_s | 0.64 |
| pod_burst.scale_down_s | 2.619 |

- idle_cp_rss_mb: 726.14
- peak_cp_rss_mb: 1463.9
- peak_cp_cpu_pct: 483.8
- idle_node_mem_used_mb: 3691.93
- peak_node_mem_used_mb: 5174.2
- idle_sample_count: 3
- load_sample_count: 192
- bootstrap.api_healthy_s: 15.934
- bootstrap.nodes_ready_s: 44.662
- bootstrap.note: kubeadm + cloudcore + co-located edgecore (00-edge-bench-metal-ke)
