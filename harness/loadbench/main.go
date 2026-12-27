package main

import (
	"bufio"
	"bytes"
	"context"
	"crypto/tls"
	"crypto/x509"
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"math"
	"net"
	"net/http"
	"os"
	"sort"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"time"
)

type LatencyStats struct {
	Count    int     `json:"count"`
	Errors   int64   `json:"errors"`
	Duration float64 `json:"duration_s"`
	OpsPerS  float64 `json:"ops_per_s"`
	MinMs    float64 `json:"min_ms"`
	MeanMs   float64 `json:"mean_ms"`
	P50Ms    float64 `json:"p50_ms"`
	P95Ms    float64 `json:"p95_ms"`
	P99Ms    float64 `json:"p99_ms"`
	MaxMs    float64 `json:"max_ms"`
}

type WatchStats struct {
	Watchers       int     `json:"watchers"`
	Updates        int     `json:"updates"`
	ExpectedEvents int     `json:"expected_events"`
	Delivered      int64   `json:"delivered_events"`
	Errors         int64   `json:"errors"`
	Duration       float64 `json:"duration_s"`
	EventsPerS     float64 `json:"events_per_s"`
	MinMs          float64 `json:"min_ms"`
	MeanMs         float64 `json:"mean_ms"`
	P50Ms          float64 `json:"p50_ms"`
	P95Ms          float64 `json:"p95_ms"`
	P99Ms          float64 `json:"p99_ms"`
	MaxMs          float64 `json:"max_ms"`
}

type PodBurstStats struct {
	TargetPods         int     `json:"target_pods"`
	AllScheduledS      float64 `json:"all_scheduled_s"`
	AllReadyS          float64 `json:"all_ready_s"`
	PodsPerS           float64 `json:"pods_per_s"`
	ScaleDownS         float64 `json:"scale_down_s"`
	FinalReadyObserved int     `json:"final_ready_observed"`
	Error              string  `json:"error,omitempty"`
}

type FullResult struct {
	Stack       string        `json:"stack"`
	Server      string        `json:"server"`
	WorkerNode  string        `json:"worker_node"`
	StartedAt   string        `json:"started_at"`
	ReadC16     LatencyStats  `json:"api_read_c16"`
	ReadC64     LatencyStats  `json:"api_read_c64"`
	List200C16  LatencyStats  `json:"api_list_200_c16"`
	WriteC16    LatencyStats  `json:"api_write_c16"`
	WriteC64    LatencyStats  `json:"api_write_c64"`
	WatchFanout WatchStats    `json:"watch_fanout"`
	PodBurst    PodBurstStats `json:"pod_burst"`
}

type Client struct {
	baseURL string
	token   string
	http    *http.Client
	watch   *http.Client
}

func newClient(server, token, caFile, certFile, keyFile string, insecure bool) (*Client, error) {
	tlsCfg := &tls.Config{InsecureSkipVerify: insecure}
	if caFile != "" {
		pemData, err := os.ReadFile(caFile)
		if err != nil {
			return nil, fmt.Errorf("read ca: %w", err)
		}
		pool := x509.NewCertPool()
		pool.AppendCertsFromPEM(pemData)
		tlsCfg.RootCAs = pool
	}
	if certFile != "" && keyFile != "" {
		cert, err := tls.LoadX509KeyPair(certFile, keyFile)
		if err != nil {
			return nil, fmt.Errorf("load client cert: %w", err)
		}
		tlsCfg.Certificates = []tls.Certificate{cert}
	}

	makeTransport := func(maxConns int) *http.Transport {
		return &http.Transport{
			TLSClientConfig: tlsCfg,
			DialContext: (&net.Dialer{
				Timeout:   10 * time.Second,
				KeepAlive: 30 * time.Second,
			}).DialContext,
			MaxIdleConns:        maxConns,
			MaxIdleConnsPerHost: maxConns,
			MaxConnsPerHost:     maxConns,
			IdleConnTimeout:     90 * time.Second,
			ForceAttemptHTTP2:   true,
		}
	}

	return &Client{
		baseURL: strings.TrimRight(server, "/"),
		token:   token,
		http:    &http.Client{Transport: makeTransport(256), Timeout: 30 * time.Second},
		watch:   &http.Client{Transport: makeTransport(128), Timeout: 0},
	}, nil
}

func (c *Client) do(ctx context.Context, method, path, contentType string, body []byte) (int, []byte, error) {
	var r io.Reader
	if body != nil {
		r = bytes.NewReader(body)
	}
	req, err := http.NewRequestWithContext(ctx, method, c.baseURL+path, r)
	if err != nil {
		return 0, nil, err
	}
	if c.token != "" {
		req.Header.Set("Authorization", "Bearer "+c.token)
	}
	if contentType != "" {
		req.Header.Set("Content-Type", contentType)
	}
	req.Header.Set("Accept", "application/json")
	resp, err := c.http.Do(req)
	if err != nil {
		return 0, nil, err
	}
	defer resp.Body.Close()
	data, err := io.ReadAll(resp.Body)
	return resp.StatusCode, data, err
}

func (c *Client) ensureNamespace(name string) error {
	ctx := context.Background()
	payload := fmt.Sprintf("{\"apiVersion\":\"v1\",\"kind\":\"Namespace\",\"metadata\":{\"name\":\"%s\"}}", name)
	code, data, err := c.do(ctx, "POST", "/api/v1/namespaces", "application/json", []byte(payload))
	if err != nil {
		return err
	}
	if code == 200 || code == 201 || code == 409 {
		return nil
	}
	return fmt.Errorf("create ns %s: HTTP %d %s", name, code, string(data))
}

func (c *Client) deleteNamespace(name string) {
	ctx := context.Background()
	_, _, _ = c.do(ctx, "DELETE", "/api/v1/namespaces/"+name, "", nil)
}

func calcStats(latNs []int64, errors int64, dur time.Duration) LatencyStats {
	s := LatencyStats{
		Count:    len(latNs),
		Errors:   errors,
		Duration: round3(dur.Seconds()),
	}
	if dur.Seconds() > 0 {
		s.OpsPerS = round2(float64(len(latNs)) / dur.Seconds())
	}
	if len(latNs) == 0 {
		return s
	}
	sort.Slice(latNs, func(i, j int) bool { return latNs[i] < latNs[j] })
	var sum float64
	for _, v := range latNs {
		sum += float64(v)
	}
	toMs := func(ns int64) float64 { return round3(float64(ns) / 1e6) }
	pct := func(p float64) float64 {
		idx := int(math.Ceil(p*float64(len(latNs)))) - 1
		if idx < 0 {
			idx = 0
		}
		if idx >= len(latNs) {
			idx = len(latNs) - 1
		}
		return toMs(latNs[idx])
	}
	s.MinMs = toMs(latNs[0])
	s.MeanMs = round3((sum / float64(len(latNs))) / 1e6)
	s.P50Ms = pct(0.50)
	s.P95Ms = pct(0.95)
	s.P99Ms = pct(0.99)
	s.MaxMs = toMs(latNs[len(latNs)-1])
	return s
}

func round2(v float64) float64 { return math.Round(v*100) / 100 }
func round3(v float64) float64 { return math.Round(v*1000) / 1000 }

func runFixedDuration(concurrency int, warmup, dur time.Duration, fn func(workerID int, seq int64) (time.Duration, error)) LatencyStats {
	if warmup > 0 {
		wCtx, cancel := context.WithTimeout(context.Background(), warmup)
		var wg sync.WaitGroup
		var seq atomic.Int64
		for i := 0; i < concurrency; i++ {
			wg.Add(1)
			go func(id int) {
				defer wg.Done()
				for wCtx.Err() == nil {
					_, _ = fn(id, seq.Add(1))
				}
			}(i)
		}
		wg.Wait()
		cancel()
	}

	ctx, cancel := context.WithTimeout(context.Background(), dur)
	defer cancel()
	perWorker := make([][]int64, concurrency)
	var errCount atomic.Int64
	var seq atomic.Int64
	var wg sync.WaitGroup
	t0 := time.Now()
	for i := 0; i < concurrency; i++ {
		wg.Add(1)
		go func(id int) {
			defer wg.Done()
			local := make([]int64, 0, 4096)
			for ctx.Err() == nil {
				d, err := fn(id, seq.Add(1))
				if ctx.Err() != nil {
					break
				}
				if err != nil {
					errCount.Add(1)
				} else {
					local = append(local, d.Nanoseconds())
				}
			}
			perWorker[id] = local
		}(i)
	}
	wg.Wait()
	elapsed := time.Since(t0)

	total := 0
	for _, l := range perWorker {
		total += len(l)
	}
	all := make([]int64, 0, total)
	for _, l := range perWorker {
		all = append(all, l...)
	}
	return calcStats(all, errCount.Load(), elapsed)
}

func runReadBench(c *Client, ns string, concurrency int) LatencyStats {
	path := "/api/v1/namespaces/" + ns + "/configmaps/bench-get-cm"
	return runFixedDuration(concurrency, 2*time.Second, 10*time.Second, func(wid int, seq int64) (time.Duration, error) {
		t0 := time.Now()
		code, _, err := c.do(context.Background(), "GET", path, "", nil)
		d := time.Since(t0)
		if err != nil {
			return d, err
		}
		if code != 200 {
			return d, fmt.Errorf("HTTP %d", code)
		}
		return d, nil
	})
}

func runListBench(c *Client, ns string, concurrency int) LatencyStats {
	path := "/api/v1/namespaces/" + ns + "/configmaps"
	return runFixedDuration(concurrency, 2*time.Second, 10*time.Second, func(wid int, seq int64) (time.Duration, error) {
		t0 := time.Now()
		code, _, err := c.do(context.Background(), "GET", path, "", nil)
		d := time.Since(t0)
		if err != nil {
			return d, err
		}
		if code != 200 {
			return d, fmt.Errorf("HTTP %d", code)
		}
		return d, nil
	})
}

func runWriteBench(c *Client, ns string, concurrency int, tag string) LatencyStats {
	payloadVal := strings.Repeat("x", 512)
	wCtx, wCancel := context.WithTimeout(context.Background(), 2*time.Second)
	var wSeq atomic.Int64
	var wWg sync.WaitGroup
	for i := 0; i < concurrency; i++ {
		wWg.Add(1)
		go func(id int) {
			defer wWg.Done()
			for wCtx.Err() == nil {
				n := wSeq.Add(1)
				name := fmt.Sprintf("w-%s-%d-%d", tag, id, n)
				body := []byte(fmt.Sprintf("{\"apiVersion\":\"v1\",\"kind\":\"ConfigMap\",\"metadata\":{\"name\":\"%s\"},\"data\":{\"v\":\"%s\"}}", name, payloadVal))
				_, _, _ = c.do(context.Background(), "POST", "/api/v1/namespaces/"+ns+"/configmaps", "application/json", body)
				_, _, _ = c.do(context.Background(), "PATCH", "/api/v1/namespaces/"+ns+"/configmaps/"+name, "application/merge-patch+json", []byte("{\"data\":{\"p\":\"1\"}}"))
				_, _, _ = c.do(context.Background(), "DELETE", "/api/v1/namespaces/"+ns+"/configmaps/"+name, "", nil)
			}
		}(i)
	}
	wWg.Wait()
	wCancel()

	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	perWorker := make([][]int64, concurrency)
	var errCount atomic.Int64
	var seq atomic.Int64
	var wg sync.WaitGroup
	t0 := time.Now()
	for i := 0; i < concurrency; i++ {
		wg.Add(1)
		go func(id int) {
			defer wg.Done()
			local := make([]int64, 0, 2048)
			for ctx.Err() == nil {
				n := seq.Add(1)
				name := fmt.Sprintf("m-%s-%d-%d", tag, id, n)
				body := []byte(fmt.Sprintf("{\"apiVersion\":\"v1\",\"kind\":\"ConfigMap\",\"metadata\":{\"name\":\"%s\"},\"data\":{\"v\":\"%s\"}}", name, payloadVal))

				t1 := time.Now()
				code, _, err := c.do(context.Background(), "POST", "/api/v1/namespaces/"+ns+"/configmaps", "application/json", body)
				d1 := time.Since(t1)
				if ctx.Err() == nil {
					if err != nil || (code != 200 && code != 201) {
						errCount.Add(1)
						continue
					}
					local = append(local, d1.Nanoseconds())
				} else {
					_, _, _ = c.do(context.Background(), "DELETE", "/api/v1/namespaces/"+ns+"/configmaps/"+name, "", nil)
					break
				}

				t2 := time.Now()
				code, _, err = c.do(context.Background(), "PATCH", "/api/v1/namespaces/"+ns+"/configmaps/"+name, "application/merge-patch+json", []byte("{\"data\":{\"p\":\"1\"}}"))
				d2 := time.Since(t2)
				if ctx.Err() == nil {
					if err != nil || code != 200 {
						errCount.Add(1)
					} else {
						local = append(local, d2.Nanoseconds())
					}
				}

				t3 := time.Now()
				code, _, err = c.do(context.Background(), "DELETE", "/api/v1/namespaces/"+ns+"/configmaps/"+name, "", nil)
				d3 := time.Since(t3)
				if ctx.Err() == nil {
					if err != nil || (code != 200 && code != 202 && code != 404) {
						errCount.Add(1)
					} else {
						local = append(local, d3.Nanoseconds())
					}
				}
			}
			perWorker[id] = local
		}(i)
	}
	wg.Wait()
	elapsed := time.Since(t0)

	total := 0
	for _, l := range perWorker {
		total += len(l)
	}
	all := make([]int64, 0, total)
	for _, l := range perWorker {
		all = append(all, l...)
	}
	return calcStats(all, errCount.Load(), elapsed)
}

type watchEvent struct {
	Type   string `json:"type"`
	Object struct {
		Metadata struct {
			Name string `json:"name"`
		} `json:"metadata"`
		Data map[string]string `json:"data"`
	} `json:"object"`
}

func runWatchFanout(c *Client, ns string, numWatchers, numUpdates int) WatchStats {
	initBody := []byte("{\"apiVersion\":\"v1\",\"kind\":\"ConfigMap\",\"metadata\":{\"name\":\"watch-target\"},\"data\":{\"seq\":\"0\"}}")
	_, _, _ = c.do(context.Background(), "POST", "/api/v1/namespaces/"+ns+"/configmaps", "application/json", initBody)

	_, listData, _ := c.do(context.Background(), "GET", "/api/v1/namespaces/"+ns+"/configmaps", "", nil)
	var listMeta struct {
		Metadata struct {
			ResourceVersion string `json:"resourceVersion"`
		} `json:"metadata"`
	}
	_ = json.Unmarshal(listData, &listMeta)
	rv := listMeta.Metadata.ResourceVersion

	ctx, cancel := context.WithTimeout(context.Background(), 90*time.Second)
	defer cancel()

	var connected atomic.Int32
	var delivered atomic.Int64
	var errCount atomic.Int64
	perWatcherLat := make([][]int64, numWatchers)
	var wg sync.WaitGroup

	for i := 0; i < numWatchers; i++ {
		wg.Add(1)
		go func(id int) {
			defer wg.Done()
			url := c.baseURL + "/api/v1/namespaces/" + ns + "/configmaps?watch=true"
			if rv != "" {
				url += "&resourceVersion=" + rv
			}
			req, err := http.NewRequestWithContext(ctx, "GET", url, nil)
			if err != nil {
				errCount.Add(1)
				return
			}
			if c.token != "" {
				req.Header.Set("Authorization", "Bearer "+c.token)
			}
			resp, err := c.watch.Do(req)
			if err != nil {
				errCount.Add(1)
				return
			}
			defer resp.Body.Close()
			if resp.StatusCode != 200 {
				errCount.Add(1)
				return
			}
			connected.Add(1)

			seen := make(map[int]bool, numUpdates)
			lats := make([]int64, 0, numUpdates)
			scanner := bufio.NewScanner(resp.Body)
			scanner.Buffer(make([]byte, 64*1024), 4*1024*1024)
			for scanner.Scan() {
				nowNs := time.Now().UnixNano()
				line := scanner.Bytes()
				if len(line) == 0 {
					continue
				}
				var ev watchEvent
				if err := json.Unmarshal(line, &ev); err != nil {
					continue
				}
				if ev.Object.Metadata.Name != "watch-target" {
					continue
				}
				seqStr := ev.Object.Data["seq"]
				tsStr := ev.Object.Data["ts_ns"]
				seqNum, err1 := strconv.Atoi(seqStr)
				tsNs, err2 := strconv.ParseInt(tsStr, 10, 64)
				if err1 != nil || err2 != nil || seqNum < 1 || seqNum > numUpdates {
					continue
				}
				if !seen[seqNum] {
					seen[seqNum] = true
					lat := nowNs - tsNs
					if lat < 0 {
						lat = 0
					}
					lats = append(lats, lat)
					delivered.Add(1)
					if len(seen) >= numUpdates {
						break
					}
				}
			}
			perWatcherLat[id] = lats
		}(i)
	}

	for i := 0; i < 100; i++ {
		if int(connected.Load()) >= numWatchers {
			break
		}
		time.Sleep(100 * time.Millisecond)
	}
	time.Sleep(500 * time.Millisecond)

	t0 := time.Now()
	for i := 1; i <= numUpdates; i++ {
		ts := time.Now().UnixNano()
		patch := []byte(fmt.Sprintf("{\"data\":{\"seq\":\"%d\",\"ts_ns\":\"%d\"}}", i, ts))
		code, _, err := c.do(context.Background(), "PATCH", "/api/v1/namespaces/"+ns+"/configmaps/watch-target", "application/merge-patch+json", patch)
		if err != nil || code != 200 {
			errCount.Add(1)
		}
	}

	doneCh := make(chan struct{})
	go func() {
		wg.Wait()
		close(doneCh)
	}()
	select {
	case <-doneCh:
	case <-time.After(15 * time.Second):
		cancel()
		<-doneCh
	}
	elapsed := time.Since(t0)

	total := 0
	for _, l := range perWatcherLat {
		total += len(l)
	}
	all := make([]int64, 0, total)
	for _, l := range perWatcherLat {
		all = append(all, l...)
	}
	ls := calcStats(all, errCount.Load(), elapsed)
	return WatchStats{
		Watchers:       numWatchers,
		Updates:        numUpdates,
		ExpectedEvents: numWatchers * numUpdates,
		Delivered:      delivered.Load(),
		Errors:         errCount.Load(),
		Duration:       ls.Duration,
		EventsPerS:     ls.OpsPerS,
		MinMs:          ls.MinMs,
		MeanMs:         ls.MeanMs,
		P50Ms:          ls.P50Ms,
		P95Ms:          ls.P95Ms,
		P99Ms:          ls.P99Ms,
		MaxMs:          ls.MaxMs,
	}
}

func runPodBurst(c *Client, ns, workerNode string, targetPods int) PodBurstStats {
	res := PodBurstStats{TargetPods: targetPods}
	nodeSel := ""
	if workerNode != "" {
		nodeSel = fmt.Sprintf("\"nodeSelector\":{\"kubernetes.io/hostname\":\"%s\"},", workerNode)
	}
	deployJSON := fmt.Sprintf("{\"apiVersion\":\"apps/v1\",\"kind\":\"Deployment\",\"metadata\":{\"name\":\"pause-burst\",\"namespace\":\"%s\"},\"spec\":{\"replicas\":0,\"selector\":{\"matchLabels\":{\"app\":\"pause-burst\"}},\"template\":{\"metadata\":{\"labels\":{\"app\":\"pause-burst\"}},\"spec\":{%s\"terminationGracePeriodSeconds\":0,\"containers\":[{\"name\":\"pause\",\"image\":\"registry.k8s.io/pause:3.10\",\"imagePullPolicy\":\"IfNotPresent\"}]}}}}", ns, nodeSel)

	code, data, err := c.do(context.Background(), "POST", "/apis/apps/v1/namespaces/"+ns+"/deployments", "application/json", []byte(deployJSON))
	if err != nil || (code != 200 && code != 201) {
		res.Error = fmt.Sprintf("create deployment failed: code=%d err=%v body=%s", code, err, string(data))
		return res
	}
	time.Sleep(1 * time.Second)

	t0 := time.Now()
	code, data, err = c.do(context.Background(), "PATCH", "/apis/apps/v1/namespaces/"+ns+"/deployments/pause-burst", "application/merge-patch+json", []byte(fmt.Sprintf("{\"spec\":{\"replicas\":%d}}", targetPods)))
	if err != nil || code != 200 {
		res.Error = fmt.Sprintf("scale up failed: code=%d err=%v body=%s", code, err, string(data))
		return res
	}

	type podList struct {
		Items []struct {
			Spec struct {
				NodeName string `json:"nodeName"`
			} `json:"spec"`
			Status struct {
				Phase      string `json:"phase"`
				Conditions []struct {
					Type   string `json:"type"`
					Status string `json:"status"`
				} `json:"conditions"`
			} `json:"status"`
		} `json:"items"`
	}

	allSchedRecorded := false
	deadline := time.Now().Add(240 * time.Second)
	for time.Now().Before(deadline) {
		code, body, err := c.do(context.Background(), "GET", "/api/v1/namespaces/"+ns+"/pods?labelSelector=app=pause-burst", "", nil)
		if err == nil && code == 200 {
			var pl podList
			if json.Unmarshal(body, &pl) == nil {
				sched := 0
				ready := 0
				for _, p := range pl.Items {
					if p.Spec.NodeName != "" {
						sched++
					}
					if p.Status.Phase == "Running" {
						isReady := false
						for _, cond := range p.Status.Conditions {
							if cond.Type == "Ready" && cond.Status == "True" {
								isReady = true
								break
							}
						}
						if isReady {
							ready++
						}
					}
				}
				res.FinalReadyObserved = ready
				if !allSchedRecorded && sched >= targetPods {
					res.AllScheduledS = round3(time.Since(t0).Seconds())
					allSchedRecorded = true
				}
				if ready >= targetPods {
					res.AllReadyS = round3(time.Since(t0).Seconds())
					if res.AllReadyS > 0 {
						res.PodsPerS = round2(float64(targetPods) / res.AllReadyS)
					}
					break
				}
			}
		}
		time.Sleep(100 * time.Millisecond)
	}
	if res.AllReadyS == 0 {
		res.Error = fmt.Sprintf("timed out waiting for %d ready pods (observed %d)", targetPods, res.FinalReadyObserved)
	}

	tDown := time.Now()
	_, _, _ = c.do(context.Background(), "PATCH", "/apis/apps/v1/namespaces/"+ns+"/deployments/pause-burst", "application/merge-patch+json", []byte("{\"spec\":{\"replicas\":0}}"))
	downDeadline := time.Now().Add(180 * time.Second)
	for time.Now().Before(downDeadline) {
		code, body, err := c.do(context.Background(), "GET", "/api/v1/namespaces/"+ns+"/pods?labelSelector=app=pause-burst", "", nil)
		if err == nil && code == 200 {
			var pl podList
			if json.Unmarshal(body, &pl) == nil && len(pl.Items) == 0 {
				res.ScaleDownS = round3(time.Since(tDown).Seconds())
				break
			}
		}
		time.Sleep(100 * time.Millisecond)
	}
	return res
}

func main() {
	stack := flag.String("stack", "unknown", "stack name")
	server := flag.String("server", "", "API server URL")
	token := flag.String("token", "", "bearer token")
	caFile := flag.String("ca", "", "CA cert PEM path")
	certFile := flag.String("cert", "", "client cert PEM path")
	keyFile := flag.String("key", "", "client key PEM path")
	insecure := flag.Bool("insecure", false, "skip TLS verify")
	workerNode := flag.String("worker-node", "", "worker node name for pod burst")
	targetPods := flag.Int("pods", 80, "pod burst count")
	outPath := flag.String("out", "", "output JSON path")
	flag.Parse()

	if *server == "" {
		fmt.Fprintln(os.Stderr, "--server is required")
		os.Exit(1)
	}

	c, err := newClient(*server, *token, *caFile, *certFile, *keyFile, *insecure)
	if err != nil {
		fmt.Fprintf(os.Stderr, "client init error: %v\n", err)
		os.Exit(1)
	}

	res := FullResult{
		Stack:      *stack,
		Server:     *server,
		WorkerNode: *workerNode,
		StartedAt:  time.Now().UTC().Format(time.RFC3339),
	}

	for _, ns := range []string{"bench-api", "bench-list", "bench-write", "bench-watch", "bench-pods"} {
		if err := c.ensureNamespace(ns); err != nil {
			fmt.Fprintf(os.Stderr, "ensureNamespace %s: %v\n", ns, err)
			os.Exit(1)
		}
	}

	cm1 := []byte(fmt.Sprintf("{\"apiVersion\":\"v1\",\"kind\":\"ConfigMap\",\"metadata\":{\"name\":\"bench-get-cm\"},\"data\":{\"payload\":\"%s\"}}", strings.Repeat("a", 1024)))
	_, _, _ = c.do(context.Background(), "POST", "/api/v1/namespaces/bench-api/configmaps", "application/json", cm1)

	fmt.Fprintln(os.Stderr, "[1/7] API Read c=16 (10s)...")
	res.ReadC16 = runReadBench(c, "bench-api", 16)
	fmt.Fprintf(os.Stderr, "  -> %.1f ops/s, p50=%.2fms p95=%.2fms p99=%.2fms err=%d\n", res.ReadC16.OpsPerS, res.ReadC16.P50Ms, res.ReadC16.P95Ms, res.ReadC16.P99Ms, res.ReadC16.Errors)

	fmt.Fprintln(os.Stderr, "[2/7] API Read c=64 (10s)...")
	res.ReadC64 = runReadBench(c, "bench-api", 64)
	fmt.Fprintf(os.Stderr, "  -> %.1f ops/s, p50=%.2fms p95=%.2fms p99=%.2fms err=%d\n", res.ReadC64.OpsPerS, res.ReadC64.P50Ms, res.ReadC64.P95Ms, res.ReadC64.P99Ms, res.ReadC64.Errors)

	fmt.Fprintln(os.Stderr, "[3/7] Seeding 200 ConfigMaps and running API List c=16 (10s)...")
	payload1K := strings.Repeat("b", 1024)
	var seedWg sync.WaitGroup
	sem := make(chan struct{}, 16)
	for i := 0; i < 200; i++ {
		seedWg.Add(1)
		sem <- struct{}{}
		go func(idx int) {
			defer seedWg.Done()
			defer func() { <-sem }()
			body := []byte(fmt.Sprintf("{\"apiVersion\":\"v1\",\"kind\":\"ConfigMap\",\"metadata\":{\"name\":\"cm-%03d\"},\"data\":{\"payload\":\"%s\"}}", idx, payload1K))
			_, _, _ = c.do(context.Background(), "POST", "/api/v1/namespaces/bench-list/configmaps", "application/json", body)
		}(i)
	}
	seedWg.Wait()
	res.List200C16 = runListBench(c, "bench-list", 16)
	fmt.Fprintf(os.Stderr, "  -> %.1f ops/s, p50=%.2fms p95=%.2fms p99=%.2fms err=%d\n", res.List200C16.OpsPerS, res.List200C16.P50Ms, res.List200C16.P95Ms, res.List200C16.P99Ms, res.List200C16.Errors)

	fmt.Fprintln(os.Stderr, "[4/7] API Write (CREATE/PATCH/DELETE) c=16 (10s)...")
	res.WriteC16 = runWriteBench(c, "bench-write", 16, "c16")
	fmt.Fprintf(os.Stderr, "  -> %.1f ops/s, p50=%.2fms p95=%.2fms p99=%.2fms err=%d\n", res.WriteC16.OpsPerS, res.WriteC16.P50Ms, res.WriteC16.P95Ms, res.WriteC16.P99Ms, res.WriteC16.Errors)

	fmt.Fprintln(os.Stderr, "[5/7] API Write (CREATE/PATCH/DELETE) c=64 (10s)...")
	res.WriteC64 = runWriteBench(c, "bench-write", 64, "c64")
	fmt.Fprintf(os.Stderr, "  -> %.1f ops/s, p50=%.2fms p95=%.2fms p99=%.2fms err=%d\n", res.WriteC64.OpsPerS, res.WriteC64.P50Ms, res.WriteC64.P95Ms, res.WriteC64.P99Ms, res.WriteC64.Errors)

	fmt.Fprintln(os.Stderr, "[6/7] Watch Fan-Out (50 watchers x 500 updates = 25,000 events)...")
	res.WatchFanout = runWatchFanout(c, "bench-watch", 50, 500)
	fmt.Fprintf(os.Stderr, "  -> delivered=%d/%d, %.1f events/s, p50=%.2fms p95=%.2fms p99=%.2fms err=%d\n",
		res.WatchFanout.Delivered, res.WatchFanout.ExpectedEvents, res.WatchFanout.EventsPerS,
		res.WatchFanout.P50Ms, res.WatchFanout.P95Ms, res.WatchFanout.P99Ms, res.WatchFanout.Errors)

	fmt.Fprintf(os.Stderr, "[7/7] Pod Scheduling & Startup Burst (0 -> %d -> 0 on %s)...\n", *targetPods, *workerNode)
	res.PodBurst = runPodBurst(c, "bench-pods", *workerNode, *targetPods)
	fmt.Fprintf(os.Stderr, "  -> scheduled=%.2fs, ready=%.2fs (%.1f pods/s), scale_down=%.2fs err=%q\n",
		res.PodBurst.AllScheduledS, res.PodBurst.AllReadyS, res.PodBurst.PodsPerS, res.PodBurst.ScaleDownS, res.PodBurst.Error)

	for _, ns := range []string{"bench-api", "bench-list", "bench-write", "bench-watch", "bench-pods"} {
		c.deleteNamespace(ns)
	}

	outBytes, _ := json.MarshalIndent(res, "", "  ")
	if *outPath != "" {
		if err := os.WriteFile(*outPath, outBytes, 0644); err != nil {
			fmt.Fprintf(os.Stderr, "write out: %v\n", err)
			os.Exit(1)
		}
	}
	fmt.Println(string(outBytes))
}
