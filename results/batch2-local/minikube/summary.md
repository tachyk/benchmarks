# minikube

iterations: 3 / 3
errors_total: 0

| metric | median |
|---|---:|
| api_read_c16.ops_per_s | 6286.4 |
| api_read_c16.p99_ms | 8.095 |
| api_read_c64.ops_per_s | 11283.74 |
| api_read_c64.p99_ms | 19.576 |
| api_list_200_c16.ops_per_s | 1958.66 |
| api_list_200_c16.p99_ms | 25.587 |
| api_write_c16.ops_per_s | 1003.15 |
| api_write_c16.p99_ms | 44.437 |
| api_write_c64.ops_per_s | 2791.27 |
| api_write_c64.p99_ms | 55.637 |
| watch_fanout.events_per_s | 6209.99 |
| watch_fanout.p50_ms | 7.257 |
| pod_burst.all_scheduled_s | 2.941 |
| pod_burst.all_ready_s | 9.347 |
| pod_burst.pods_per_s | 8.56 |
| pod_burst.scale_down_s | 2.858 |

- idle_cp_rss_mb: 525.37
- peak_cp_rss_mb: 1165.64
- peak_cp_cpu_pct: 725.7
- idle_node_mem_used_mb: 3104.17
- peak_node_mem_used_mb: 4409.4
- idle_sample_count: 3
- load_sample_count: 81
- bootstrap.api_healthy_s: 103.133
- bootstrap.nodes_ready_s: 106.917
- bootstrap.note: minikube start --driver=docker --wait=all
