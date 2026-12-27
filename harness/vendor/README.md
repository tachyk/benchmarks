# Third-party binaries

The harness expects these binaries in this directory. They are not committed.

| Binary | Version used | Source |
|---|---|---|
| `loadbench` | sha256 `88275ea4dd6e184059958f8974ca4999da7acad1307183c6529141d21bbb9d22` | build from `../loadbench` with `go build -o ../vendor/loadbench .` |
| `kube-burner` | 2.9.0 | https://github.com/kube-burner/kube-burner/releases/tag/v2.9.0 (`kube-burner-V2.9.0-linux-x86_64.tar.gz`, asset sha256 `55064eedf80acaf4a39c4e46eadde5307fdf5dbf85242aefe4ea1e7a3bc68176`) |
| `clusterloader2` | kubernetes/perf-tests `ab827c4dd4b2d39cd0686e16b1332227b23ea855` | `git clone https://github.com/kubernetes/perf-tests && cd perf-tests && git checkout ab827c4dd4b2d39cd0686e16b1332227b23ea855 && cd clusterloader2 && CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -trimpath -o clusterloader2 ./cmd` |
| `kubectl` | matching the cluster under test | https://dl.k8s.io/release/ |
| `kubeone` | 1.15.2 (Batch 1 KubeOne stack only) | https://github.com/kubermatic/kubeone/releases |
| `talosctl` | 1.15.0 (Batch 1 Talos stack only) | https://github.com/siderolabs/talos/releases |
