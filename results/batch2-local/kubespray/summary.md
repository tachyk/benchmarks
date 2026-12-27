# kubespray

iterations: 3 / 3
errors_total: 0

| metric | median |
|---|---:|
| api_read_c16.ops_per_s | 5978.84 |
| api_read_c16.p99_ms | 8.846 |
| api_read_c64.ops_per_s | 10490.35 |
| api_read_c64.p99_ms | 20.795 |
| api_list_200_c16.ops_per_s | 1656.95 |
| api_list_200_c16.p99_ms | 37.18 |
| api_write_c16.ops_per_s | 1016.41 |
| api_write_c16.p99_ms | 43.381 |
| api_write_c64.ops_per_s | 2886.03 |
| api_write_c64.p99_ms | 58.608 |
| watch_fanout.events_per_s | 6509.59 |
| watch_fanout.p50_ms | 6.759 |
| pod_burst.all_scheduled_s | 2.942 |
| pod_burst.all_ready_s | 9.501 |
| pod_burst.pods_per_s | 8.42 |
| pod_burst.scale_down_s | 2.587 |

- idle_cp_rss_mb: 664.97
- peak_cp_rss_mb: 1359.34
- peak_cp_cpu_pct: 596.7
- idle_node_mem_used_mb: 3771.43
- peak_node_mem_used_mb: 5194.7
- idle_sample_count: 3
- load_sample_count: 81
- bootstrap.api_healthy_s: 423.188
- bootstrap.nodes_ready_s: 425.067
- bootstrap.note: ansible-playbook cluster.yml (includes containerd, etcd, kubeadm, Calico)
