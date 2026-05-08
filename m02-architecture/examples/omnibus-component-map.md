# Omnibus Component Map

This reference document describes every process managed by the Omnibus `runit` supervisor on a single-node GitLab installation. Each component entry includes its default port(s), primary role, and failure impact.

---

## Component Reference Table

| Component | Process Name | Default Port(s) | Protocol | Role | Failure Impact |
|-----------|-------------|-----------------|----------|------|----------------|
| **NGINX** | `nginx` | 80, 443 | HTTP/HTTPS | Reverse proxy and TLS termination. Routes incoming traffic to Workhorse (web), GitLab Shell (SSH is separate), Registry, Mattermost, and Pages. Also serves static assets directly. | All web and API traffic fails. Git over HTTPS fails. GitLab is completely inaccessible to external clients. |
| **GitLab Workhorse** | `gitlab-workhorse` | 8181 (socket) | HTTP (Unix socket or TCP) | Smart reverse proxy written in Go. Handles large file uploads/downloads (Git push/pull, artifact upload), long-running HTTP connections, WebSocket proxying, and SendURL/SendFile responses. Prevents large data transfers from blocking Puma workers. | Web UI returns 502. Git pushes/pulls fail. Large file operations fail. Puma may still be running but unreachable. |
| **Puma (Rails)** | `puma` | 8080 (socket) | HTTP (Unix socket) | The main GitLab Rails application. Handles all business logic: authentication, authorisation, API requests, webhook processing, and rendering. Runs as a pool of worker processes. | Web UI returns 502/503. REST API fails. GitLab GraphQL API fails. Git access still possible via Gitaly directly (if runner hooks are functional) but most features unavailable. |
| **Sidekiq** | `sidekiq` | N/A (no inbound port) | Redis queue consumer | Background job processor. Handles: email notifications, pipeline scheduling, repository housekeeping (gc, repack), Elasticsearch indexing, webhook delivery, mirror sync, LFS object migrations, and hundreds of other async tasks. | All async operations stop. Pipelines may queue but not start (or start with delays if scheduler is Sidekiq-based). Email stops. Webhooks queue up. Long-running operations (imports, exports) hang. |
| **GitLab Shell** | `sshd` (OpenSSH + GitLab Shell hook) | 22 | SSH | Handles Git over SSH. GitLab Shell is a Go binary invoked by OpenSSH's `AuthorizedKeysCommand` and as the forced command for git users. It authenticates SSH keys via the GitLab API and then proxies git-upload-pack/git-receive-pack commands to Gitaly via gRPC. | Git push/pull over SSH fails. HTTPS git operations are unaffected. |
| **Gitaly** | `gitaly` | 8075 (gRPC) | gRPC (HTTP/2) | The sole owner of Git repository data on disk. All Git operations (read and write) go through Gitaly's gRPC API. Implements git operations as RPC calls. Responsible for: repository creation, pack file operations, tree/blob reads, blame, diff, and all Git plumbing. | **Critical:** All Git operations fail. Repository reads fail (code browsing, CI checkout). Repository writes fail (push, MR creation). GitLab application returns errors for any project page. This is the highest-impact single failure point for repository access. |
| **PostgreSQL** | `postgresql` | 5432 | PostgreSQL wire protocol | Primary relational database. Stores all application metadata: users, projects, groups, issues, MRs, CI job records, pipeline records, security findings, audit events, CODEOWNERS rules, approval rules, and all other structured data. | **Critical:** GitLab Rails cannot start or crashes. Web UI fails. API fails. No data can be read or written. Complete service outage. |
| **PgBouncer** | `pgbouncer` | 6432 | PostgreSQL wire protocol | Connection pooling proxy for PostgreSQL. Puma opens many short-lived DB connections; PgBouncer pools them to prevent PostgreSQL connection exhaustion. | Rails falls back to connecting directly to PostgreSQL (if configured). Under high load, PostgreSQL connection limits may be hit causing 500 errors. |
| **Redis** | `redis` | 6379 | RESP (Redis Serialisation Protocol) | In-memory data store. Serves multiple functions: (1) Sidekiq job queues, (2) Rails session cache, (3) Fragment/page cache, (4) Rate limiting counters, (5) ActionCable WebSocket pub/sub. | Sidekiq stops processing jobs (queues in memory only). Sessions may be lost (users logged out). CI pipelines may stop scheduling. WebSocket connections (live updates) fail. Under some configurations, Rails may crash. |
| **Prometheus** | `prometheus` | 9090 | HTTP (metrics scrape) | Time-series metrics collection. Scrapes metrics from all Omnibus components (NGINX, Puma, Sidekiq, Gitaly, Postgres exporter, Redis exporter, etc.). GitLab's built-in performance monitoring dashboard. | Metrics collection stops. Existing metrics data is preserved. GitLab performance monitoring dashboard shows stale data. Alerting rules stop evaluating (if Alertmanager is configured). No impact on GitLab functionality. |
| **Alertmanager** | `alertmanager` | 9093 | HTTP | Receives alerts from Prometheus and routes them to notification channels (email, PagerDuty, Slack, etc.). | Prometheus alerts queue but are not sent. No notifications for GitLab health issues. No impact on GitLab functionality. |
| **Node Exporter** | `node-exporter` | 9100 | HTTP (metrics) | Exports host-level OS metrics (CPU, memory, disk, network) to Prometheus. | Host metrics unavailable in Prometheus. No impact on GitLab functionality. |
| **GitLab Exporter** | `gitlab-exporter` | 9168 | HTTP (metrics) | Exports GitLab application-level metrics not directly available from Rails: database row counts, Redis queue depths, CI queue wait times, etc. | GitLab application metrics unavailable. No functional impact. |
| **Registry** | `registry` | 5000 | HTTP (Docker Registry API v2) | Container registry. Stores Docker image layers and manifests. Integrated with GitLab authentication so project permissions control registry access. | `docker push/pull` operations fail. Container Scanning cannot pull images for scanning. CI jobs that push/pull from the GitLab registry fail. Does not affect Git operations. |
| **Mattermost** | `mattermost` | 8065 | HTTP | Optional built-in team messaging. Integrated with GitLab for slash commands and notifications. | Mattermost chat unavailable. No impact on core GitLab functionality. |
| **GitLab Pages** | `gitlab-pages` | 8090 | HTTP | Static site hosting from GitLab repositories. Serves content from `gl-pages` Git refs. | Hosted static sites (*.gitlab.io or custom domains) unavailable. No impact on core GitLab functionality. |
| **Mailroom** | `mailroom` | N/A | IMAP client | Polls an email inbox and converts incoming emails into GitLab actions (reply to issue via email, create issue via email). | Reply-by-email stops working. No impact on other functionality. |
| **Logrotate** | `logrotate` | N/A | N/A | Rotates and compresses GitLab log files to prevent disk exhaustion. | Log files grow without bound. Over time, disk may fill and cause service failure. |

---

## Dependency Graph

Understanding startup order and dependencies is critical for troubleshooting:

```
                    ┌──────────────┐
                    │  PostgreSQL  │ ← Must start first
                    └──────┬───────┘
                           │
                    ┌──────▼───────┐
                    │   PgBouncer  │ ← Pools connections to PostgreSQL
                    └──────┬───────┘
                           │
         ┌─────────────────▼──────────────────┐
         │                                    │
  ┌──────▼───────┐                    ┌───────▼──────┐
  │    Redis     │                    │    Gitaly    │
  └──────┬───────┘                    └───────┬──────┘
         │                                    │
         └──────────────┬─────────────────────┘
                        │
                ┌───────▼──────┐
                │ Puma (Rails) │ ← Needs PostgreSQL + Redis + Gitaly
                └───────┬──────┘
                        │
           ┌────────────┼────────────┐
           │            │            │
    ┌──────▼─────┐  ┌───▼───┐  ┌────▼────┐
    │ Workhorse  │  │Sidekiq│  │  Shell  │
    └──────┬─────┘  └───────┘  └─────────┘
           │
    ┌──────▼─────┐
    │   NGINX    │ ← Last to start, first to accept external traffic
    └────────────┘
```

---

## Key Configuration Files

| Component | Configuration File | Key Parameters |
|-----------|-------------------|----------------|
| All (Omnibus) | `/etc/gitlab/gitlab.rb` | Master configuration — all component settings |
| NGINX | Auto-generated from `gitlab.rb` | TLS certs, custom headers, rate limiting |
| Puma | Auto-generated | Workers, threads, timeout |
| Gitaly | `/var/opt/gitlab/gitaly/config.toml` | Storage paths, concurrency limits |
| PostgreSQL | `/var/opt/gitlab/postgresql/data/postgresql.conf` | Max connections, shared_buffers |
| Redis | `/var/opt/gitlab/redis/redis.conf` | maxmemory, persistence mode |
| Prometheus | `/var/opt/gitlab/prometheus/prometheus.yml` | Scrape targets, retention |

---

## Diagnostic Commands

```bash
# Check status of all Omnibus services
sudo gitlab-ctl status

# Tail logs for a specific component
sudo gitlab-ctl tail gitaly
sudo gitlab-ctl tail sidekiq
sudo gitlab-ctl tail puma

# Restart a single component
sudo gitlab-ctl restart gitaly

# Run the GitLab Rails health check
sudo gitlab-rake gitlab:check

# Check database connectivity
sudo gitlab-rake gitlab:db:check

# Check Gitaly connectivity
sudo gitlab-rake gitlab:gitaly:check

# Check overall health (returns JSON)
curl --silent https://gitlab.example.com/-/health

# Check readiness (all components)
curl --silent https://gitlab.example.com/-/readiness?all=1 | python3 -m json.tool
```

---

## Common Failure Scenarios and First Response

| Symptom | Likely Component | First Diagnostic Step |
|---------|-----------------|----------------------|
| Web UI returns 502 | Puma or Workhorse down | `sudo gitlab-ctl status puma`, `sudo gitlab-ctl tail workhorse` |
| Git push over HTTPS fails with 401 | NGINX/Workhorse auth chain | Check Rails logs: `sudo gitlab-ctl tail gitlab-rails/production.log` |
| Git push over SSH fails | GitLab Shell or Gitaly | `sudo gitlab-ctl status sshd`, check `/var/log/gitlab/gitlab-shell/gitlab-shell.log` |
| Pipelines queued but not starting | Sidekiq stopped | `sudo gitlab-ctl status sidekiq`, check queue depth in Admin > Monitoring > Background Jobs |
| No email notifications | Sidekiq or Mailroom | Check Sidekiq `mailers` queue depth |
| Repository pages 500 error | Gitaly down | `sudo gitlab-ctl status gitaly`, `sudo gitlab-ctl tail gitaly` |
| Slow page loads, no errors | PostgreSQL slow queries | Enable slow query log in `postgresql.conf`, check `pg_stat_statements` |
| Container image push fails | Registry | `sudo gitlab-ctl status registry` |
