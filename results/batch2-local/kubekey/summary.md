# kubekey

iterations: 3 / 3
errors_total: 0

| metric | median |
|---|---:|
| api_read_c16.ops_per_s | 6775.93 |
| api_read_c16.p99_ms | 8.885 |
| api_read_c64.ops_per_s | 11512.15 |
| api_read_c64.p99_ms | 20.155 |
| api_list_200_c16.ops_per_s | 1811.4 |
| api_list_200_c16.p99_ms | 39.353 |
| api_write_c16.ops_per_s | 931.24 |
| api_write_c16.p99_ms | 46.339 |
| api_write_c64.ops_per_s | 3039.31 |
| api_write_c64.p99_ms | 56.804 |
| watch_fanout.events_per_s | 6103.05 |
| watch_fanout.p50_ms | 7.073 |
| pod_burst.all_scheduled_s | 2.935 |
| pod_burst.all_ready_s | 9.562 |
| pod_burst.pods_per_s | 8.37 |
| pod_burst.scale_down_s | 2.711 |

- idle_cp_rss_mb: 907.2
- peak_cp_rss_mb: 1763.12
- peak_cp_cpu_pct: 668.9
- idle_node_mem_used_mb: 3872.83
- peak_node_mem_used_mb: 6074.1
- idle_sample_count: 3
- load_sample_count: 81
- bootstrap.api_healthy_s: 125.168
- bootstrap.nodes_ready_s: 166.47
- bootstrap.note: kk create cluster (includes containerd, etcd, kubeadm, Calico)
