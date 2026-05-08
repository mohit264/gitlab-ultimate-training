# M02 — GitLab Architecture & Deployment Models

**Track:** Foundation | **Duration:** 60 min | **Level:** L2 — Conceptual

---

## Learning Objectives

By the end of this module you will be able to:

1. Compare the three GitLab deployment models and describe the operational responsibility boundary for each.
2. Map the primary Omnibus components (NGINX, Puma, Workhorse, Sidekiq, Gitaly, etc.) to their roles and failure impacts.
3. Explain GitLab Runner architecture: executor types, shell vs Docker vs Kubernetes executors, and autoscaling.
4. Select an appropriate reference architecture given a stated concurrency and user count.
5. Describe the data flow for a single Git push from client to persistent storage.

---

## 1. Deployment Models

GitLab offers three fundamentally different deployment models. Understanding which model a customer uses is essential before any architecture conversation.

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                         GitLab Deployment Models                             │
├───────────────────┬─────────────────────┬───────────────────────────────────┤
│   GitLab.com      │  Self-Managed        │  GitLab Dedicated                 │
│   (SaaS)          │  (Omnibus / Helm)    │  (Single-tenant SaaS)             │
├───────────────────┼─────────────────────┼───────────────────────────────────┤
│ GitLab operates   │ Customer operates    │ GitLab operates a dedicated        │
│ all infrastructure│ all infrastructure  │ instance for a single customer     │
│                   │                     │                                    │
│ Shared tenancy    │ Private infra        │ Single-tenant, private AWS VPC     │
│                   │                     │                                    │
│ GitLab manages    │ Customer manages     │ GitLab manages all updates         │
│ all updates       │ all updates         │ Customer controls update window    │
│                   │                     │                                    │
│ No network        │ Full network         │ Private networking available        │
│ isolation         │ isolation           │ (PrivateLink, VPN)                 │
│                   │                     │                                    │
│ Tier: all tiers   │ Tier: all tiers      │ Tier: Ultimate only                │
└───────────────────┴─────────────────────┴───────────────────────────────────┘
```

### 1.1 GitLab.com

The multi-tenant SaaS offering. GitLab operates the fleet; customers manage namespaces (groups and projects). Suitable for organisations that:
- Do not have data residency requirements that preclude US/EU cloud infrastructure
- Want zero operational overhead for GitLab itself
- Are comfortable with shared compute (CI jobs run on GitLab's shared runner fleet by default)

**Operational responsibility:** GitLab owns everything below the namespace level. Customers own project configuration, CI pipelines, and data within their namespace.

### 1.2 Self-Managed (Omnibus Package or Helm Charts)

The customer installs and operates GitLab on their own infrastructure. Two installation methods:
- **Omnibus package:** A single `.deb`/`.rpm` that bundles all dependencies (NGINX, PostgreSQL, Redis, Gitaly, etc.). Suitable for single-node or small HA deployments. Configured via `/etc/gitlab/gitlab.rb`.
- **GitLab Helm Chart (Cloud Native):** Deploys all components as separate Kubernetes pods. Suitable for cloud-native, auto-scaling enterprise deployments. More operational complexity in exchange for elasticity.

**Operational responsibility:** Customer owns the entire stack — infrastructure, OS patching, GitLab upgrades, backup/restore, HA configuration, monitoring.

### 1.3 GitLab Dedicated

A single-tenant SaaS offering where GitLab provisions and operates a dedicated GitLab instance in the customer's preferred AWS region. The customer's data never comingles with other tenants. GitLab manages upgrades; the customer controls the maintenance window.

Suitable for organisations with:
- Strict data residency requirements (specific AWS region)
- Compliance requirements that prohibit shared tenancy but no desire to operate GitLab internally
- Need for Private networking (AWS PrivateLink)

---

## 2. Omnibus Component Architecture

When GitLab is installed via Omnibus, the following components run as supervised processes (managed by `runit`). See `examples/omnibus-component-map.md` for the full reference table.

```
                         ┌─────────────────────────────────────────┐
                         │            GitLab Server Host            │
                         │                                          │
   Client (browser/git)  │  ┌───────┐    ┌───────────┐             │
         │               │  │ NGINX │───▶│ Workhorse │             │
         │ :443 (HTTPS)  │  │ :80/  │    │ :8181     │             │
         └──────────────▶│  │ :443  │    └─────┬─────┘             │
                         │  └───────┘          │                   │
                         │                     │ (smart HTTP proxy) │
                         │              ┌──────▼──────┐             │
                         │              │    Puma     │             │
                         │              │  (Rails)    │             │
                         │              │  :8080      │             │
                         │              └──────┬──────┘             │
                         │                     │                   │
                         │     ┌───────────────┼───────────────┐   │
                         │     │               │               │   │
                         │  ┌──▼──┐       ┌───▼───┐      ┌────▼──┐│
                         │  │Redis│       │Sidekiq│      │Gitaly ││
                         │  │:6379│       │(async)│      │:8075  ││
                         │  └─────┘       └───────┘      └───┬───┘│
                         │                                    │    │
                         │                             ┌──────▼──┐ │
                         │  ┌─────────────┐            │  Git    │ │
                         │  │ PostgreSQL  │            │ repos   │ │
                         │  │  :5432      │            │(disk)   │ │
                         │  └─────────────┘            └─────────┘ │
                         │                                          │
                         │  ┌─────────────┐  ┌───────────────────┐ │
                         │  │ Prometheus  │  │   GitLab Shell    │ │
                         │  │   :9090     │  │   (SSH :22)       │ │
                         │  └─────────────┘  └───────────────────┘ │
                         └─────────────────────────────────────────┘
```

### Data Flow: Git Push (HTTPS)

1. Client connects to **NGINX** on port 443 (TLS termination)
2. NGINX proxies to **GitLab Workhorse** (:8181)
3. Workhorse checks with **Puma (Rails)** whether the user is authenticated and has push access
4. Workhorse takes over the data stream and streams the pack data directly to **Gitaly** via gRPC (bypassing Puma for the heavy data transfer)
5. **Gitaly** writes the received pack objects to disk and runs server-side Git hooks (pre-receive, update, post-receive)
6. Gitaly's post-receive hook invokes **GitLab Shell** or calls back to Rails to trigger pipeline creation, update MR state, etc.
7. **Sidekiq** processes the asynchronous jobs queued by Rails (pipeline scheduling, notifications, index updates)
8. **PostgreSQL** stores all metadata (pipeline records, MR state, user data)
9. **Redis** stores job queues (Sidekiq uses Sidekiq queues in Redis) and session/cache data

### Data Flow: Git Push (SSH)

1. Client connects to **GitLab Shell** on port 22 (OpenSSH)
2. GitLab Shell authenticates the SSH key via API call to Rails
3. GitLab Shell proxies the git-receive-pack stream to **Gitaly** via gRPC
4. Same steps 5–9 as above

---

## 3. GitLab Runner Architecture

GitLab Runner is a separate open-source agent that polls GitLab for pending CI jobs and executes them. It is **not** part of the Omnibus package — it runs on separate infrastructure.

```
┌─────────────────────────────────────────────────────────────┐
│                     GitLab Runner Architecture               │
│                                                             │
│  ┌─────────────────┐           ┌──────────────────────────┐ │
│  │   GitLab Server  │  poll/   │     GitLab Runner        │ │
│  │                 │◀─respond─▶│                          │ │
│  │  CI Job Queue   │           │  ┌────────────────────┐  │ │
│  │  (Redis/DB)     │           │  │  Executor          │  │ │
│  └─────────────────┘           │  │                    │  │ │
│                                │  │  Shell             │  │ │
│                                │  │  Docker            │  │ │
│                                │  │  Docker Machine    │  │ │
│                                │  │  Kubernetes        │  │ │
│                                │  │  Custom            │  │ │
│                                │  └────────────────────┘  │ │
│                                └──────────────────────────┘ │
└─────────────────────────────────────────────────────────────┘
```

### Executor Types

| Executor | Isolation | Use Case | Prerequisite |
|----------|-----------|---------|--------------|
| **Shell** | None (runs as runner user on host) | Simple scripts, no containerisation needed | None |
| **Docker** | Container per job | Most workloads; clean environment per job | Docker daemon on runner host |
| **Docker Machine** | VM per job (autoscaling) | Legacy autoscaling on cloud VMs | Docker Machine binary (deprecated) |
| **Kubernetes** | Pod per job | Cloud-native autoscaling | Kubernetes cluster + RBAC |
| **Instance** | VM per job (next-gen autoscaling) | Replacement for Docker Machine | Cloud provider credentials |
| **Custom** | Defined by user | Exotic environments | Custom executor scripts |

### Runner Registration Levels

- **Instance Runners:** Available to all projects in the GitLab instance (admin-controlled). GitLab.com shared runners are Instance Runners.
- **Group Runners:** Available to all projects in a group and its subgroups.
- **Project Runners:** Dedicated to a single project.

### Autoscaling with Kubernetes Executor

When using the Kubernetes executor, each CI job is run in its own Pod. The GitLab Runner controller (or the Kubernetes executor itself) schedules pods into the cluster. This is the recommended pattern for large-scale enterprise installations because:
- Pod isolation eliminates job cross-contamination
- Kubernetes HPA/cluster autoscaler can scale runner capacity automatically
- Runner itself does not need to be sized for peak load

---

## 4. Reference Architectures

GitLab publishes tested reference architectures for Self-Managed deployments. The key tiers:

| Architecture | Concurrent Users | vCPUs (total) | RAM (total) | HA? |
|-------------|-----------------|---------------|-------------|-----|
| 1k users | 1,000 | 8 vCPU | 16 GB | No |
| 3k users | 3,000 | 20 vCPU | 40 GB | No |
| 10k users | 10,000 | 64 vCPU | 128 GB | Yes |
| 25k users | 25,000 | 120 vCPU | 240 GB | Yes |
| 50k users | 50,000 | 200 vCPU | 400 GB | Yes |

**Important:** "Users" in these architectures refers to **active concurrent users**, not registered user count. An organisation with 5,000 developers but low simultaneous activity may fit a 1k architecture.

The 10k+ architectures require:
- Separate PostgreSQL HA (Patroni + PgBouncer)
- Separate Redis HA (Redis Sentinel or Cluster)
- Multiple Puma nodes behind a load balancer
- Gitaly Cluster (Praefect) for repository HA (covered in M10)
- Object storage for artifacts, LFS, uploads (S3-compatible)

---

## 5. Object Storage

For any production Self-Managed deployment, GitLab should be configured to store artifacts, LFS objects, container registry images, backups, and uploads in **object storage** (S3, GCS, Azure Blob, or any S3-compatible store like MinIO). Storing these on local disk creates:
- Capacity constraints at scale
- HA challenges (NFS is explicitly not recommended — see M09)
- Backup complexity

GitLab supports a "consolidated object storage" configuration where a single `storage` block in `gitlab.rb` covers all object types.

---

## Knowledge Check Questions

**Q1 (L2):** A customer tells you they must keep all source code within their own AWS account in `ap-southeast-1` (Singapore) and cannot use shared multi-tenant infrastructure. Which deployment model should they choose, and what is the key operational difference vs Self-Managed?

> **Answer:** **GitLab Dedicated** — it provides single-tenant isolation within a specific AWS region with no shared infrastructure, while GitLab handles all operational concerns (upgrades, patching, HA). Self-Managed would also satisfy the data residency requirement but requires the customer to operate the platform. The key operational difference is: with Dedicated, GitLab performs all upgrades and infrastructure management; with Self-Managed, the customer does.

**Q2 (L3):** During a Git push via HTTPS, which component performs TLS termination, and which component actually writes the Git objects to disk? What is the architectural reason the data path goes through Workhorse instead of directly through Puma (Rails)?

> **Answer:** **NGINX** terminates TLS. **Gitaly** writes Git objects to disk. The data path goes through **Workhorse** rather than Puma because Puma (a Ruby/Rails process) is not efficient at streaming large binary data — it would consume a Puma worker thread for the entire duration of the upload, starving other requests. Workhorse is a Go process designed for high-throughput binary streaming. It handles the pack data stream efficiently and proxies it to Gitaly via gRPC while Puma handles only the lightweight authorisation check.

**Q3 (L2):** What is the difference between a Group Runner and an Instance Runner, and in what scenario would you recommend a Group Runner over an Instance Runner?

> **Answer:** An **Instance Runner** is available to all projects across the entire GitLab instance. A **Group Runner** is registered to a specific group and is only available to projects in that group and its subgroups. Recommend Group Runners when: (a) different business units need different runner configurations (e.g., compliance team needs runners with audit logging enabled, while dev team needs fast unlogged runners); (b) a business unit has dedicated hardware for their builds; (c) you need to prevent one group's jobs from consuming runner capacity reserved for another group; or (d) the runners require access to group-specific network resources or secrets.

**Q4 (L3):** A customer is running a Self-Managed GitLab instance storing Git repositories on an NFS mount shared between two Puma nodes. They are experiencing intermittent `ESTALE` errors and repository corruption. What is the root cause, and what is the correct remediation?

> **Answer:** The root cause is that GitLab's use of NFS for Git repository storage is known to cause race conditions and stale file handle errors under concurrent access, because Git's file locking mechanisms do not translate reliably across NFS. The correct remediation is to migrate repository storage to **Gitaly** (which is the required architecture as of GitLab 14.x — direct NFS for repository data is explicitly deprecated and removed). With Gitaly, repositories live on Gitaly node local disk, and all access goes through Gitaly's gRPC API, which provides proper serialisation and locking. For HA, Praefect is added in front of multiple Gitaly nodes (covered in M10).

**Q5 (L2):** A platform engineer is sizing a new Self-Managed GitLab instance for an organisation with 8,000 registered developers. Sprints are 2 weeks, and the team estimates that at peak (Monday morning, sprint start) approximately 600 developers are active simultaneously. Which reference architecture is appropriate?

> **Answer:** The **3k user architecture** is appropriate. The key sizing metric is **concurrent active users**, not registered user count. With 600 peak concurrent users, the 3k architecture (sized for 1,000 concurrent users, with headroom) provides adequate capacity. Do not size for registered user count (8,000) as this would significantly over-provision. However, the engineer should also evaluate CI pipeline concurrency (job execution rate) — if sprint starts also trigger a large burst of pipelines, runner capacity (separate from the GitLab application architecture) may need independent scaling.

---

*See also: [omnibus-component-map.md](./examples/omnibus-component-map.md)*

*Next module: [M03 — Tier Comparison & Licensing](../m03-tier-comparison/README.md)*
