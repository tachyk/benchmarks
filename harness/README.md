# Harness

Scripts used for the Scaleway Elastic Metal benchmark.

| Path | Purpose |
|---|---|
| `config.env.example` | Configuration template. Copy to `config.env`. `SCW_SECRET_KEY` is read from the environment only. |
| `provision-metal.sh`, `reinstall-os.sh`, `cleanup-metal.sh` | Create, reinstall and delete the benchmark server |
| `orchestrate.sh` | Batch 1: sequential run with the WAN load generator (`run-bench.sh`) |
| `batch2.sh` | Batch 2: sequential run with the local load generator, kube-burner and ClusterLoader2 |
| `run-bench.sh` | Bootstrap timing, idle sampling and loadbench from the harness machine |
| `run-loadbench-local.sh` | loadbench on the server against `127.0.0.1` |
| `run-kube-burner.sh`, `kube-burner/` | kube-burner 2.9.0 node-density and api-density workloads and summary |
| `run-clusterloader2.sh`, `clusterloader2/` | ClusterLoader2 single-node pod startup test and summary |
| `stacks/` | Install, bootstrap, sampling and metadata for each stack |
| `lib/` | Shared shell helpers and summary scripts |
| `loadbench/` | Go source of the loadbench client |
| `vendor/README.md` | Third-party binaries and versions |

The Scaleway project ID was removed from the defaults. Set `SCW_PROJECT_ID` in `config.env`.
