# Praefect — Prometheus Monitoring Queries

**Purpose:** Reference of PromQL queries for monitoring a Praefect HA cluster. These queries target the metrics exposed by Praefect on port 9652 and by Gitaly on ports 9236/9237/9238.

**Prometheus scrape config (add to prometheus.yml):**

```yaml
scrape_configs:
  - job_name: praefect
    static_configs:
      - targets: ['praefect-node:9652']
    labels:
      component: praefect

  - job_name: gitaly
    static_configs:
      - targets:
          - 'gitaly-1:9236'
          - 'gitaly-2:9237'
          - 'gitaly-3:9238'
    labels:
      component: gitaly
```

---

## 1. Replication Lag

**What it measures:** How many seconds behind the primary a secondary node is, in terms of replication queue age.

```promql
# Current maximum age of pending replication jobs (across all nodes)
max(
  praefect_replication_jobs_created_seconds_ago{state="ready"}
) by (virtual_storage, target_node_storage)
```

**Normal range:** < 5 seconds under normal load.  
**Warning threshold:** > 30 seconds.  
**Critical threshold:** > 120 seconds (2 minutes).

```promql
# Alert rule (Prometheus alerting)
- alert: PraefectReplicationLagHigh
  expr: >
    max(praefect_replication_jobs_created_seconds_ago{state="ready"})
    by (virtual_storage, target_node_storage) > 30
  for: 2m
  labels:
    severity: warning
  annotations:
    summary: "Praefect replication lag high on {{ $labels.target_node_storage }}"
    description: >
      Replication lag is {{ $value }}s for virtual storage {{ $labels.virtual_storage }},
      target {{ $labels.target_node_storage }}. Normal is < 5s.
      Investigate: check if the secondary is healthy and can connect to the primary.
```

---

## 2. Replication Queue Depth

**What it measures:** Number of pending replication jobs waiting to be executed.

```promql
# Queue depth by state (ready, in_progress, failed) and target node
praefect_replication_queue_jobs_total by (state, target_node_storage)
```

**Normal range:** 0–50 pending jobs during active push periods.  
**Warning threshold:** > 500 jobs in `ready` state for > 5 minutes.  
**Critical threshold:** > 5000 jobs OR any jobs in `failed` state (failed = retries exhausted).

```promql
# Alert: failed replication jobs (unrecoverable)
- alert: PraefectReplicationJobsFailing
  expr: praefect_replication_queue_jobs_total{state="failed"} > 0
  for: 1m
  labels:
    severity: critical
  annotations:
    summary: "Praefect replication jobs failed permanently"
    description: >
      {{ $value }} replication jobs are in 'failed' state for
      target {{ $labels.target_node_storage }}. These will not be retried.
      Manual intervention required: check if target node has sufficient disk space
      and can accept connections from Praefect.
```

```promql
# Rate of replication jobs being processed (health indicator)
rate(praefect_replication_jobs_total{state="completed"}[5m])
```

---

## 3. Node Health Status

**What it measures:** Whether Praefect considers each Gitaly node healthy.

```promql
# Node health: 1 = healthy, 0 = unhealthy
praefect_node_health_count{health="healthy"} / praefect_node_health_count
```

```promql
# Alert: a Gitaly node is marked unhealthy by Praefect
- alert: GitalyNodeUnhealthy
  expr: >
    praefect_node_health_count{health="healthy"} /
    praefect_node_health_count < 1
  for: 1m
  labels:
    severity: critical
  annotations:
    summary: "Gitaly node {{ $labels.gitaly_storage }} is unhealthy"
    description: >
      Praefect is marking {{ $labels.gitaly_storage }} as unhealthy.
      All writes are being routed away from this node.
      If this is the primary: failover procedure may need to be initiated.
      Run: gitlab-ctl praefect dial-nodes
```

---

## 4. Write Throughput

**What it measures:** Rate of write RPCs (git push, branch create, etc.) processed by Praefect.

```promql
# Write RPC throughput (requests per second)
rate(gitaly_service_client_requests_total{grpc_service=~"gitaly.SmartHTTPService|gitaly.OperationService"}[5m])
```

```promql
# Error rate for write operations
rate(gitaly_service_client_requests_total{grpc_code!="OK", grpc_service=~"gitaly.SmartHTTPService|gitaly.OperationService"}[5m])
/ rate(gitaly_service_client_requests_total{grpc_service=~"gitaly.SmartHTTPService|gitaly.OperationService"}[5m])
```

**Normal range:** Error rate < 0.1% (0.001).  
**Warning threshold:** Error rate > 1% for 5 minutes.

---

## 5. Gitaly RPC Latency

**What it measures:** Latency of gRPC calls from Praefect to Gitaly nodes.

```promql
# 99th percentile latency for all Gitaly RPCs (by storage node)
histogram_quantile(0.99,
  rate(gitaly_service_client_requests_duration_seconds_bucket[5m])
) by (gitaly_storage)
```

```promql
# 50th percentile (median) — good baseline for "is anything slow?"
histogram_quantile(0.50,
  rate(gitaly_service_client_requests_duration_seconds_bucket[5m])
) by (grpc_method, gitaly_storage)
```

**Expected latency ranges:**

| Operation | p50 | p99 | p99 Alert Threshold |
|-----------|-----|-----|---------------------|
| `InfoRefsUploadPack` (git fetch/clone) | < 50ms | < 500ms | 2s |
| `PostReceivePack` (git push) | < 100ms | < 2s | 10s |
| `GetBlob` | < 10ms | < 200ms | 1s |
| `TreeEntry` | < 5ms | < 100ms | 500ms |

---

## 6. Pack Objects Cache Hit Rate (Gitaly)

**What it measures:** How effectively the pack objects cache is serving git clone/fetch requests.

```promql
# Cache hit rate (1.0 = 100% hits, 0 = 0% hits)
rate(gitaly_pack_objects_served_bytes_total{cache_lookup="hit"}[5m])
/ rate(gitaly_pack_objects_served_bytes_total[5m])
```

**Normal range:** > 0.5 (50% hit rate) for popular repositories.  
A low hit rate under high clone load suggests the cache is undersized or max_age is too short.

---

## 7. Praefect Transaction Voting

**What it measures:** Success rate of distributed transactions (voting mechanism that ensures write durability).

```promql
# Transaction vote outcomes (should be mostly "agreed")
rate(praefect_transactions_total[5m]) by (vote)
```

```promql
# Alert: high rate of cancelled or failed transactions
- alert: PraefectTransactionVoteFailing
  expr: >
    rate(praefect_transactions_total{vote=~"cancelled|failed"}[5m])
    / rate(praefect_transactions_total[5m]) > 0.05
  for: 5m
  labels:
    severity: warning
  annotations:
    summary: "Praefect transaction vote failure rate is high"
    description: >
      More than 5% of Praefect transactions are being cancelled or failing.
      This indicates a secondary node may be having intermittent connectivity
      or performance issues. Check gitaly-2 and gitaly-3 for errors.
```

---

## 8. Disk Usage on Gitaly Nodes

**What it measures:** Available disk space on each Gitaly node's repository storage.

```promql
# Available disk space in bytes
node_filesystem_avail_bytes{mountpoint="/var/opt/gitlab/git-data"}
  / node_filesystem_size_bytes{mountpoint="/var/opt/gitlab/git-data"}
```

```promql
# Alert: disk is > 80% full
- alert: GitalyDiskSpaceWarning
  expr: >
    1 - (node_filesystem_avail_bytes{mountpoint="/var/opt/gitlab/git-data"}
    / node_filesystem_size_bytes{mountpoint="/var/opt/gitlab/git-data"}) > 0.80
  for: 5m
  labels:
    severity: warning
  annotations:
    summary: "Gitaly node {{ $labels.instance }} disk is {{ $value | humanizePercentage }} full"
    description: >
      At the current growth rate, disk will be full in approximately
      {{ (1 - $value) / deriv(1 - node_filesystem_avail_bytes{instance="$labels.instance"}[24h]) }}s.
      Plan: run git gc on large repositories, archive old projects, or expand storage.
```

---

## 9. Generation Number Divergence

**What it measures:** Whether any Gitaly node's generation numbers diverge, indicating a potential split-brain or missed replication.

This metric is not exposed directly by Praefect; it must be queried from PostgreSQL:

```sql
-- Run on the Praefect PostgreSQL database
-- Shows the generation number spread per repository
SELECT
  r.relative_path,
  MAX(sr.generation) AS max_generation,
  MIN(sr.generation) AS min_generation,
  MAX(sr.generation) - MIN(sr.generation) AS generation_gap,
  STRING_AGG(sr.storage || '=' || sr.generation::text, ', ' ORDER BY sr.storage) AS node_generations
FROM storage_repositories sr
JOIN repositories r ON r.id = sr.repository_id
GROUP BY r.id, r.relative_path
HAVING MAX(sr.generation) - MIN(sr.generation) > 0
ORDER BY generation_gap DESC
LIMIT 20;
```

**Normal range:** `generation_gap = 0` for all repositories (all nodes in sync).  
**Investigation trigger:** Any repository with `generation_gap > 0` that persists for > 5 minutes after the replication queue shows empty.

---

## Dashboard Summary (Grafana Panel Titles)

A complete Grafana dashboard for Praefect should include these panels:

| Row | Panel | Query |
|-----|-------|-------|
| Overview | Active nodes | Count of nodes with `health="healthy"` |
| Overview | Replication queue depth | Sum of `praefect_replication_queue_jobs_total{state="ready"}` |
| Overview | Transaction success rate | `rate(praefect_transactions_total{vote="agreed"}[5m]) / rate(praefect_transactions_total[5m])` |
| Write path | Write RPC rate | `rate(gitaly_service_client_requests_total)[5m]` |
| Write path | Write RPC p99 latency | `histogram_quantile(0.99, ...)` |
| Write path | Write error rate | Error rate % |
| Replication | Jobs by state over time | `praefect_replication_queue_jobs_total` by state |
| Replication | Replication lag per node | Max job age by target node |
| Storage | Disk usage % per node | `node_filesystem_avail_bytes` |
| Storage | Pack objects cache hit rate | Per storage |
