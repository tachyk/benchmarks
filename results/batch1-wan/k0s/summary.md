# k0s

iterations: 3 / 3
errors_total: 0

| metric | median |
|---|---:|
| api_read_c16.ops_per_s | 172.2 |
| api_read_c16.p99_ms | 144.107 |
| api_read_c64.ops_per_s | 527.78 |
| api_read_c64.p99_ms | 228.462 |
| api_list_200_c16.ops_per_s | 153.51 |
| api_list_200_c16.p99_ms | 147.533 |
| api_write_c16.ops_per_s | 158.91 |
| api_write_c16.p99_ms | 140.253 |
| api_write_c64.ops_per_s | 453.37 |
| api_write_c64.p99_ms | 345.124 |
| watch_fanout.events_per_s | 546.29 |
| watch_fanout.p50_ms | 91.559 |
| pod_burst.all_scheduled_s | 3.563 |
| pod_burst.all_ready_s | 22.382 |
| pod_burst.pods_per_s | 3.57 |
| pod_burst.scale_down_s | 3.018 |

- idle_cp_rss_mb: 545.12
- peak_cp_rss_mb: 771.89
- peak_cp_cpu_pct: 80.1
- idle_node_mem_used_mb: 3021.1
- peak_node_mem_used_mb: 3931.1
- idle_sample_count: 3
- load_sample_count: 137
- bootstrap.api_healthy_s: 7.941
- bootstrap.nodes_ready_s: 42.0
- bootstrap.note: reconstructed from server logs: bootstrap started 19:53:31 CET, kube-apiserver Serving securely on [::]:6443 at 19:53:38.941 CET, node NodeReady at 19:54:13 CET; the live health check hung because it called kubectl, which k0s does not install
