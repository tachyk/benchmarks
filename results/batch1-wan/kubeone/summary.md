# kubeone

iterations: 3 / 3
errors_total: 0

| metric | median |
|---|---:|
| api_read_c16.ops_per_s | 181.2 |
| api_read_c16.p99_ms | 111.841 |
| api_read_c64.ops_per_s | 711.37 |
| api_read_c64.p99_ms | 117.911 |
| api_list_200_c16.ops_per_s | 166.22 |
| api_list_200_c16.p99_ms | 125.3 |
| api_write_c16.ops_per_s | 116.18 |
| api_write_c16.p99_ms | 188.252 |
| api_write_c64.ops_per_s | 450.92 |
| api_write_c64.p99_ms | 200.891 |
| watch_fanout.events_per_s | 470.11 |
| watch_fanout.p50_ms | 100.347 |
| pod_burst.all_scheduled_s | 3.257 |
| pod_burst.all_ready_s | 25.067 |
| pod_burst.pods_per_s | 3.19 |
| pod_burst.scale_down_s | 2.843 |

- idle_cp_rss_mb: 655.92
- peak_cp_rss_mb: 920.33
- peak_cp_cpu_pct: 108.0
- idle_node_mem_used_mb: 3343.8
- peak_node_mem_used_mb: 4282.3
- idle_sample_count: 3
- load_sample_count: 147
- bootstrap.api_healthy_s: 215.106
- bootstrap.nodes_ready_s: 217.538
- bootstrap.note: kubeone apply includes package install, kubeadm init and Canal
