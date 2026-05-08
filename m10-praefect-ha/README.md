# M10 — Praefect: Gitaly Cluster High Availability

**Track:** Advanced Enterprise | **Duration:** 90 min | **Level:** L4 — Expert

---

## Learning Objectives

By the end of this module you will be able to:

1. Explain Praefect's role as a stateful gRPC proxy in front of a Gitaly cluster.
2. Describe the write path: synchronous primary write + asynchronous secondary replication.
3. Explain generation numbers and how they prevent split-brain scenarios.
4. Describe the read distribution strategy and the consistency trade-offs.
5. Map the Praefect PostgreSQL schema: virtual storages, nodes, repositories, replication events.
6. Explain failover mechanisms and what happens when the primary Gitaly node fails.
7. Describe the PostgreSQL HA dependency and what happens when Praefect's database becomes unavailable.

---

## 1. Praefect's Role

Praefect is a **stateful gRPC proxy** that sits between GitLab application components (Rails, Workhorse, Sidekiq) and a cluster of Gitaly nodes. From the perspective of Rails, Praefect looks like a single Gitaly node. Internally, Praefect coordinates writes across multiple Gitaly nodes to provide High Availability.

```
                        ┌──────────────────────────────────────────────────────┐
                        │                Praefect Cluster                       │
                        │                                                      │
  Rails / Workhorse ──▶ │  Praefect (gRPC proxy)                               │
  (via virtual storage) │  ┌──────────────────────────────────────────────┐   │
                        │  │  PostgreSQL (Praefect state)                  │   │
                        │  │  - repository_assignments (primary mapping)   │   │
                        │  │  - replication_queue (async replication jobs) │   │
                        │  │  - storage_repositories (generation numbers)  │   │
                        │  └──────────────────────────────────────────────┘   │
                        │         │                                            │
                        │  ┌──────▼──────────────────────────────────────┐    │
                        │  │         Gitaly Cluster (3 nodes)            │    │
                        │  │                                              │    │
                        │  │  gitaly-1 (PRIMARY)    gitaly-2    gitaly-3 │    │
                        │  │  ● Full replica        ● Replica   ● Replica│    │
                        │  │  ← writes go here      ← async    ← async   │    │
                        │  └──────────────────────────────────────────────┘   │
                        └──────────────────────────────────────────────────────┘
```

### What "Stateful" Means

Unlike a stateless load balancer, Praefect maintains authoritative state in PostgreSQL about:
- Which Gitaly node is the **primary** for each repository
- The **generation number** of each repository on each node
- The **replication queue** of pending async replications
- Which nodes are **healthy** (based on health check polling)

Without this state, Praefect could not perform consistent routing, detect replication lag, or coordinate failover.

---

## 2. The Write Path

Every write to a repository (push, merge, ref update) flows through Praefect:

```
git push ──▶ Workhorse ──▶ Praefect
                                │
                 ┌──────────────▼───────────────────┐
                 │           WRITE PATH              │
                 │                                   │
                 │  1. Route write to PRIMARY         │
                 │     (gitaly-1 in this example)    │
                 │                ↓                  │
                 │  2. gitaly-1 receives the write   │
                 │     Runs pre-receive hook         │
                 │     Writes to disk                │
                 │     Returns success to Praefect   │
                 │                ↓                  │
                 │  3. Praefect increments           │
                 │     GENERATION NUMBER in          │
                 │     PostgreSQL for this repo      │
                 │     Generation: N → N+1           │
                 │                ↓                  │
                 │  4. Praefect enqueues             │
                 │     REPLICATION JOBS in           │
                 │     PostgreSQL for each secondary │
                 │     (gitaly-2, gitaly-3)          │
                 │                ↓                  │
                 │  5. Praefect returns SUCCESS      │
                 │     to Workhorse                  │
                 │     (BEFORE secondaries           │
                 │      have replicated)             │
                 │                ↓                  │
                 │  6. ASYNC: Gitaly nodes poll      │
                 │     replication queue and apply   │
                 │     pending replications          │
                 └───────────────────────────────────┘
```

### Consistency Model

The write path is **strong consistency on primary, eventual consistency on secondaries**:
- Writes are durable as soon as the primary acknowledges
- Secondaries will eventually be consistent (typically within seconds)
- This is the same consistency model as most database primary-replica setups

### Strong Consistency Mode (Optional)

Praefect supports an optional **strong consistency mode** where writes are sent to a quorum of nodes before returning success. This eliminates the read-your-writes lag on secondaries but at the cost of higher write latency and reduced availability (writes fail if a quorum cannot be reached).

---

## 3. Generation Numbers

Generation numbers are the mechanism Praefect uses to track which node has the most up-to-date copy of each repository and to prevent split-brain.

### The Schema

In PostgreSQL, the key table is `storage_repositories`:
```sql
CREATE TABLE storage_repositories (
    virtual_storage TEXT NOT NULL,  -- e.g., "default"
    relative_path   TEXT NOT NULL,  -- e.g., "@hashed/ab/cd/abc123.git"
    storage         TEXT NOT NULL,  -- e.g., "gitaly-1"
    generation      BIGINT,         -- current generation on this node
    PRIMARY KEY (virtual_storage, relative_path, storage)
);
```

### How Generation Numbers Prevent Split-Brain

Scenario: Primary (gitaly-1) goes down mid-write, gitaly-2 is promoted:

```
Before failure:
  gitaly-1: repo generation = 5 (primary, had the write)
  gitaly-2: repo generation = 4 (secondary, slightly behind)
  gitaly-3: repo generation = 4 (secondary)
  PostgreSQL: generation = 5

gitaly-1 fails. Praefect detects via health check.
Failover: Praefect consults PostgreSQL.
  gitaly-2: generation 4 (PostgreSQL records this)
  gitaly-3: generation 4 (same)

Praefect promotes gitaly-2 as new primary.
PostgreSQL records: "gitaly-2 is primary, generation 4"

gitaly-1 comes back online.
gitaly-1 reports: "I have generation 5"
Praefect checks PostgreSQL: "gitaly-2 is now primary at generation 4"

Praefect knows: gitaly-1 has a higher generation than the current primary.
This is the split-brain signal: gitaly-1 has writes that gitaly-2 doesn't.

Praefect resolves this by:
  Option A: Demote gitaly-1, replicate from gitaly-2 (discard gitaly-1's extra write)
  Option B: Check if gitaly-1's extra commits are reachable — if so, promote gitaly-1 back
  
In practice, Praefect requires manual intervention for split-brain resolution.
This is intentional: automated resolution risks data loss.
```

### Why Generation Numbers, Not SHA Comparison?

Comparing SHAs would require fetching the ref list from each node (a gRPC call per node). With generation numbers, the decision can be made using only the PostgreSQL state (no Gitaly calls needed). This is important when Gitaly nodes are partially unavailable.

---

## 4. Read Distribution

Reads (clone, fetch, file browsing) can be served by any node that has the correct generation of the repository. Praefect distributes reads across all healthy, up-to-date nodes.

### Read Distribution Strategies

| Strategy | Behaviour | Use Case |
|----------|-----------|---------|
| `primary-reads` | All reads go to the primary | Strict consistency required; reads never served stale data |
| `replication-factor` | Reads distributed across all up-to-date nodes | Default; balances load, may serve reads from secondaries |

With `replication-factor` (default), a read request:
1. Praefect checks which nodes have the repository at the current generation
2. Praefect picks a node (round-robin or random) from the up-to-date set
3. If no secondary is at current generation, Praefect falls back to primary

### Read Consistency Trade-Off

Because secondaries are slightly behind the primary (replication is async), a read immediately after a write might hit a secondary that hasn't replicated yet. This means:
- A developer pushes code → the push acknowledgement comes from the primary
- A CI job starts and clones the code → Praefect might route this clone to a secondary
- If the secondary hasn't replicated yet → the CI job might not see the latest commit

**Mitigation:** Praefect tracks "replicated up to generation N" per node. When routing a read, it only uses nodes that have the current generation. For recently written repos, this may mean all reads go to primary until secondaries catch up.

---

## 5. Failover

When the primary Gitaly node fails:

```
Failure Detection:
  Praefect health-checks each Gitaly node every ~10 seconds.
  If a node misses a configurable number of checks → marked unhealthy.
  Default: 3 consecutive failures = unhealthy.

Failover Decision:
  Praefect checks PostgreSQL for candidate secondaries.
  Candidates: healthy nodes with the highest generation for each repo.
  Praefect performs a "failover" election:
    - Each repo can have a different new primary (per-repo failover)
    - This is intentional: different repos may have different replication lag
    - Repo A: gitaly-2 has gen=5 (matches primary), promoted to primary
    - Repo B: gitaly-3 has gen=5 (matches primary), promoted to primary
    - Repo C: neither secondary has gen=5, primary is gitaly-1 (unreachable)
              → Repo C is UNAVAILABLE until gitaly-1 recovers
              → This prevents serving stale data

After Failover:
  New primary starts accepting writes.
  Replication queue is drained (secondaries catch up with new primary).
  When old primary recovers, it is demoted to secondary.
  Old primary's newer generations are reconciled (or discarded if in conflict).
```

### What Cannot Be Automatically Recovered

If the primary fails between writing an object and replicating to secondaries, and the primary does not recover, those writes are **lost**. Praefect does not guarantee zero data loss — it only guarantees that at least one copy of committed writes exists. For stricter durability, use **synchronous replication** (writes wait for N replicas to acknowledge).

---

## 6. PostgreSQL Dependency

Praefect uses PostgreSQL as its authoritative state store. This creates a critical dependency:

| Praefect Postgres State | Impact |
|------------------------|--------|
| **Available** | Full Praefect functionality: reads, writes, replication, failover |
| **Read-only** | Praefect can serve reads (from cached state), but cannot process writes |
| **Unavailable** | **Complete Praefect outage** — no reads, no writes, cluster is down |

This is why **Praefect's PostgreSQL must also be HA** (using Patroni or a managed PostgreSQL service). A single PostgreSQL instance for Praefect is a single point of failure that defeats the purpose of Gitaly Cluster.

---

## Knowledge Check Questions

**Q1 (L4):** Explain why Praefect returns success to the client as soon as the primary acknowledges a write, before secondaries have replicated. What is the risk, and what configuration option changes this behaviour?

> **Answer:** Praefect returns success immediately to minimise write latency — waiting for secondary replication would add the secondary's replication lag to every write latency. The risk is that if the primary fails immediately after returning success (before replication), the data is lost (the secondary doesn't have it). The configuration option that changes this is **strong consistency mode** (or "synchronous replication"). With this enabled, Praefect waits for a configurable quorum of replicas to acknowledge the write before returning success. This eliminates the data loss window but increases write latency and reduces write availability (if fewer nodes than the quorum are healthy, writes fail).

**Q2 (L4):** What is the primary use of generation numbers in Praefect, and why can't Praefect simply compare the HEAD SHA of each node to determine which has the most current data?

> **Answer:** Generation numbers serve as a lightweight, database-queryable proxy for "which node has the most recent writes." The primary use is: (1) failover election — quickly determine which secondary has the least replication lag without making gRPC calls to potentially unhealthy nodes, and (2) routing — only route reads to nodes at the current generation. Comparing HEAD SHAs instead would require: making a gRPC call to each node's `FindBranch` or similar RPC to get the current ref state, which fails if the node is unhealthy (the very situation where you need the comparison most). Generation numbers are stored in PostgreSQL, always accessible regardless of Gitaly node health, enabling failover decisions purely from database state.

**Q3 (L4):** A Praefect cluster has 3 Gitaly nodes. The primary (gitaly-1) fails. Repository A has generation 42 on gitaly-2 and generation 41 on gitaly-3. Repository B has generation 17 on both gitaly-2 and gitaly-3. What does Praefect do for each repository, and why do different repositories potentially get different new primaries?

> **Answer:** For Repository A: gitaly-2 has generation 42 (highest available), so Praefect promotes gitaly-2 as the new primary for Repository A. Repository A has at most 1 write that might be missing (the diff between gen 41 and 42 on gitaly-3), but gitaly-2 has the full data. For Repository B: both gitaly-2 and gitaly-3 have the same generation (17), so either can be promoted. Praefect picks one (e.g., gitaly-2) as the new primary. Different repositories have different primaries because: each repository independently tracks its replication state, and during the period before failure, different repositories received different numbers of writes, resulting in different replication lag on each secondary. Per-repo primary assignment allows the healthiest node for each specific repository to become its primary, maximising data availability across the cluster.

**Q4 (L4):** Explain what happens during the following sequence: (1) Developer pushes to main branch, (2) Praefect records the write on the primary, (3) The primary acknowledges success, (4) Praefect's PostgreSQL database becomes unavailable. What can the Praefect cluster do? What cannot it do?

> **Answer:** State after step (3): the write is durable on the primary Gitaly disk. Praefect's PostgreSQL is unavailable. What Praefect CAN do: serve reads from cached state — Praefect can continue routing reads to Gitaly nodes based on its last known state (cached in memory). The Gitaly nodes themselves are healthy. What Praefect CANNOT do: (1) process new writes — Praefect cannot record the new generation number or update the replication queue without PostgreSQL; (2) perform failover — failover decisions require PostgreSQL for accurate generation number comparison; (3) drain the replication queue — no new replication events can be read from the queue; (4) accept new repositories or delete repositories. In practice, this means the cluster degrades to "read-only" for Git operations and "fully unavailable" for write operations. This underscores why Praefect's PostgreSQL must itself be HA (Patroni or managed cloud database).

**Q5 (L4):** A platform engineer is considering whether to deploy Gitaly Cluster (Praefect) or simply using two independent Gitaly nodes behind a load balancer with a shared NFS storage between them. Explain why the shared NFS approach is architecturally incorrect, even if it appears simpler.

> **Answer:** Shared NFS between two "independent" Gitaly nodes recreates exactly the problem Gitaly was designed to solve (see M09). With shared NFS: (1) Both Gitaly nodes access the same filesystem — this is concurrent filesystem access with all the ESTALE, lock contention, and race condition problems of the pre-Gitaly architecture. (2) Git operations (especially repack and ref updates) use file locking (e.g., `packed-refs.lock`, `LOCK_EX` on pack files) that do not have reliable semantics over NFS. (3) If both Gitaly nodes process a push simultaneously, they can corrupt the repository. In contrast, Praefect maintains **one primary per repository** — only one Gitaly node (the primary) ever writes to a given repository at any point. Other nodes are read-only replicas. This serialisation is the entire point of Praefect. Two Gitaly nodes with shared NFS provides no HA benefit and introduces all the original NFS problems.

---

*See also:*
- *[01-praefect-config.toml](./examples/01-praefect-config.toml)*
- *[02-prometheus-alerts.yml](./examples/02-prometheus-alerts.yml)*

*Next module: [M11 — Hands-On Labs](../m11-labs/README.md)*
