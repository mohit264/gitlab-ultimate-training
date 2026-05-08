# Lab 8 — Praefect HA Failover & Failure Mode Diagnosis

**Module:** M09 — Gitaly Architecture / M10 — Praefect High Availability  
**Duration:** 90 minutes  
**Difficulty:** L4 Expert  
**Track:** Advanced Enterprise

---

## Learning Objectives

By the end of this lab you will be able to:

1. Start a complete Praefect cluster using Docker Compose and verify node health.
2. Execute the normal write path: clone a repo, push a commit, verify replication to all secondaries.
3. Simulate secondary node failure and confirm degraded-mode operation.
4. Inspect the Praefect replication queue to understand how catch-up replication works.
5. Simulate primary node failure and perform a manual failover using the Praefect CLI.
6. Use the dataloss assessment command and make an informed accept-dataloss decision.
7. Understand generation numbers and how they protect against split-brain.

---

## Prerequisites

- Docker Desktop installed and running (Docker Engine 20.10+)
- Docker Compose v2 (`docker compose` not `docker-compose`)
- At least 4 GB of free RAM (the cluster uses ~2 GB)
- Ports 2305, 8075, 8076, 8077, 5432 available on localhost
- Familiarity with TOML configuration files
- M09 and M10 module content completed

---

## Architecture Overview

The lab cluster simulates a production Praefect HA setup:

```
                      ┌─────────────────────────────────────────┐
                      │          Docker Compose Network          │
                      │                                          │
  GitLab Client ──────┤──► Praefect :2305  ──► gitaly-1 :8075  │
  (git push/clone)    │         │           ──► gitaly-2 :8076  │
                      │         │           ──► gitaly-3 :8077  │
                      │         │                                │
                      │    PostgreSQL :5432                      │
                      │    (replication state DB)                │
                      └─────────────────────────────────────────┘
```

- **Praefect** proxies all git operations, determines the primary Gitaly node, routes writes, and enqueues replication jobs for secondaries.
- **gitaly-1** is the initial primary for the `default` virtual storage.
- **gitaly-2** and **gitaly-3** are secondaries.
- **PostgreSQL** stores the replication queue, generation numbers, and node election data.

---

## Step-by-Step Instructions

### Step 1 — Start the Docker Compose Cluster

```bash
cd lab8-praefect-failover-simulation/solution

# Start all services in detached mode
docker compose up -d

# Wait ~15 seconds for services to fully initialize, then check status
docker compose ps
```

All services should show status `Up` or `healthy`. If any service shows `Exit`, check its logs:

```bash
docker compose logs praefect
docker compose logs gitaly-1
docker compose logs postgres
```

**Common startup issue:** If Praefect shows `connection refused` to PostgreSQL, it started before PostgreSQL was ready. Restart Praefect only:

```bash
docker compose restart praefect
```

---

### Step 2 — Verify Cluster Health

Use the Praefect CLI to check node connectivity:

```bash
# Dial all configured Gitaly nodes from inside the Praefect container
docker compose exec praefect \
  /usr/local/bin/praefect -config /etc/praefect/praefect.toml dial-nodes

# List virtual storages and their health
docker compose exec praefect \
  /usr/local/bin/praefect -config /etc/praefect/praefect.toml list-storages
```

Expected output from `dial-nodes` shows all three Gitaly nodes with `status: OK`.

**Check that PostgreSQL migration ran:**

```bash
docker compose exec postgres \
  psql -U praefect -d praefect_production -c "\dt"
```

You should see Praefect's schema tables: `node_status`, `repositories`, `storage_repositories`, `replication_queue`, `replication_queue_job_lock`, etc.

---

### Step 3 — Baseline Test: Clone, Push, Verify Replication

**Create a test repository via Praefect:**

```bash
# The Praefect gRPC admin API creates repositories
# We use grpc_cli if available, or praefect's repository create subcommand
docker compose exec praefect \
  /usr/local/bin/praefect -config /etc/praefect/praefect.toml \
  create-repository \
  --virtual-storage default \
  --relative-path test-repo.git

# Verify the repo was created on the primary
docker compose exec gitaly-1 \
  ls /var/opt/gitlab/git-data/repositories/@hashed/
```

**Clone via Praefect and push a commit:**

```bash
# Clone using git, routing through Praefect
# In a real setup, this uses GitLab's HTTP or SSH front-end
# In the lab, we use the Gitaly gRPC endpoint via a helper or simulate via Docker exec

docker compose exec gitaly-1 \
  git -C /var/opt/gitlab/git-data/repositories \
  init --bare test-repo.git

docker compose exec gitaly-1 \
  git -C /var/opt/gitlab/git-data/repositories/test-repo.git \
  config receive.denyCurrentBranch ignore

# Create a commit directly on gitaly-1 (simulating a push through Praefect)
docker compose exec gitaly-1 bash -c '
  cd /tmp
  rm -rf testclone
  git clone /var/opt/gitlab/git-data/repositories/test-repo.git testclone
  cd testclone
  git config user.email "lab@test.local"
  git config user.name "Lab User"
  echo "# Test repo for Praefect lab" > README.md
  git add README.md
  git commit -m "Initial commit via gitaly-1"
  git push origin HEAD:main
'
```

**Verify replication to secondaries:**

In a production Praefect setup, after writing to the primary, Praefect queues replication jobs. Check the queue:

```bash
docker compose exec postgres \
  psql -U praefect -d praefect_production -c "
    SELECT
      job->>'change' AS change_type,
      job->>'target_node_storage' AS target,
      job->>'relative_path' AS repo,
      state,
      created_at,
      updated_at
    FROM replication_queue
    ORDER BY created_at DESC
    LIMIT 10;
  "
```

---

### Step 4 — Simulate a Secondary Failure

```bash
# Stop gitaly-2 to simulate a secondary node failure
docker stop $(docker compose ps -q gitaly-2)

# Verify the cluster detects the failure
docker compose exec praefect \
  /usr/local/bin/praefect -config /etc/praefect/praefect.toml dial-nodes
# gitaly-2 should show status: UNAVAILABLE
```

**Test reads still work with 2 of 3 nodes healthy:**

```bash
# Praefect can still route reads to gitaly-1 or gitaly-3
docker compose exec gitaly-1 bash -c '
  git -C /var/opt/gitlab/git-data/repositories/test-repo.git log --oneline
'
```

**Push a new commit while secondary is down:**

```bash
docker compose exec gitaly-1 bash -c '
  cd /tmp/testclone
  echo "Change while gitaly-2 is down" >> README.md
  git add README.md
  git commit -m "Commit during secondary failure"
  git push origin HEAD:main
'
```

This commit is written to gitaly-1 (primary). Praefect will queue a replication job for gitaly-2, but the job cannot execute until gitaly-2 comes back online.

**Check the replication queue shows a pending job for gitaly-2:**

```bash
docker compose exec postgres \
  psql -U praefect -d praefect_production -c "
    SELECT
      job->>'target_node_storage' AS target,
      state,
      attempt,
      created_at
    FROM replication_queue
    WHERE state IN ('ready', 'in_progress', 'failed')
    ORDER BY created_at DESC;
  "
```

---

### Step 5 — Check Replication Queue Depth

```bash
docker compose exec postgres \
  psql -U praefect -d praefect_production -c "
    SELECT
      job->>'target_node_storage' AS node,
      state,
      COUNT(*) AS job_count
    FROM replication_queue
    GROUP BY 1, 2
    ORDER BY 1, 2;
  "
```

Note the depth for `gitaly-2` — it should have at least 1 pending job (more if you pushed multiple commits while it was down).

---

### Step 6 — Bring the Secondary Back and Verify Catch-Up

```bash
# Restart gitaly-2
docker start $(docker compose ps -q gitaly-2 2>/dev/null || docker compose ps --format json | python3 -c "import sys,json;[print(c['ID']) for c in json.load(sys.stdin) if 'gitaly-2' in c.get('Name','')]")

# Or simply:
docker compose start gitaly-2

# Wait 10 seconds for Praefect to detect the node is back
sleep 10

# Check dial-nodes — gitaly-2 should be OK again
docker compose exec praefect \
  /usr/local/bin/praefect -config /etc/praefect/praefect.toml dial-nodes

# Wait for replication to drain — the pending job should clear within 30 seconds
sleep 30
docker compose exec postgres \
  psql -U praefect -d praefect_production -c "
    SELECT
      job->>'target_node_storage' AS node,
      state,
      COUNT(*) AS job_count
    FROM replication_queue
    WHERE state IN ('ready', 'in_progress', 'failed')
    GROUP BY 1, 2;
  "
# Expect: no rows (all jobs completed)

# Verify gitaly-2 has caught up: its log should match gitaly-1
docker compose exec gitaly-2 \
  git -C /var/opt/gitlab/git-data/repositories/test-repo.git log --oneline
```

---

### Step 7 — Simulate Primary Failure

```bash
# Stop gitaly-1 (the primary)
docker compose stop gitaly-1

# Verify Praefect detects primary failure
docker compose exec praefect \
  /usr/local/bin/praefect -config /etc/praefect/praefect.toml dial-nodes
```

At this point, **no writes are accepted** by Praefect. Reads may still work from secondary nodes depending on your `read_distribution_disabled` configuration. Praefect does NOT automatically promote a secondary — it requires manual failover.

---

### Step 8 — Execute Manual Failover

Run the dataloss assessment first — always assess before failing over:

```bash
docker compose exec praefect \
  /usr/local/bin/praefect -config /etc/praefect/praefect.toml dataloss \
  --virtual-storage default
```

The output shows, for each repository, which nodes are behind the primary's generation number. If all secondaries are fully replicated, the assessment shows no dataloss. If a secondary is behind, it shows how many operations were not replicated.

**If the assessment shows no dataloss (safe failover):**

```bash
# Promote gitaly-2 as the new primary
docker compose exec praefect \
  /usr/local/bin/praefect -config /etc/praefect/praefect.toml \
  set-replication-factor \
  --virtual-storage default \
  --repository test-repo.git \
  --replication-factor 2
```

**If the assessment shows dataloss (risky failover):**

```bash
# Accept dataloss for a specific repository — USE WITH CAUTION
# This command acknowledges that you are willing to lose the unreplicated writes.
docker compose exec praefect \
  /usr/local/bin/praefect -config /etc/praefect/praefect.toml \
  accept-dataloss \
  --virtual-storage default \
  --repository test-repo.git \
  --authoritative-storage gitaly-2
```

See `solution/failover-runbook.md` for the full decision matrix.

---

### Step 9 — Run the Dataloss Assessment

After failover, verify the cluster is operating with the new primary:

```bash
# Full dataloss report
docker compose exec praefect \
  /usr/local/bin/praefect -config /etc/praefect/praefect.toml dataloss \
  --virtual-storage default

# List current primary assignment per repository
docker compose exec postgres \
  psql -U praefect -d praefect_production -c "
    SELECT
      repository_id,
      storage,
      generation,
      verified_at
    FROM storage_repositories
    ORDER BY repository_id, storage;
  "
```

---

### Step 10 — Restart the Former Primary and Re-Join the Cluster

```bash
docker compose start gitaly-1

# After restart, gitaly-1 will have a stale generation number.
# Praefect will detect it is behind and queue catch-up replication FROM gitaly-2.
sleep 15

# Verify gitaly-1 has caught up
docker compose exec praefect \
  /usr/local/bin/praefect -config /etc/praefect/praefect.toml dataloss \
  --virtual-storage default
# Expect: no dataloss reported
```

---

### Step 11 — Verification Checklist

- [ ] `docker compose up -d` started all 5 services (postgres, praefect, gitaly-1, gitaly-2, gitaly-3) and `docker compose ps` shows all healthy
- [ ] `dial-nodes` output showed all 3 Gitaly nodes with `OK` status before any failure simulation
- [ ] After stopping gitaly-2, at least one replication queue entry appeared in the `replication_queue` table with `state = 'ready'`
- [ ] After restarting gitaly-2 and waiting 30 seconds, the replication queue showed 0 pending jobs — confirming catch-up replication completed
- [ ] After stopping gitaly-1 (primary), Praefect rejected write operations (`dial-nodes` showed gitaly-1 as `UNAVAILABLE`)
- [ ] The `dataloss` command output was reviewed and the decision to failover was documented (safe vs. accept-dataloss)
- [ ] After `accept-dataloss` or safe failover, the `storage_repositories` table shows gitaly-2 with the highest `generation` value for `test-repo.git`
- [ ] After restarting gitaly-1 and waiting, `dataloss` reports no dataloss — confirming gitaly-1 caught up as a secondary

---

## Clean-Up

```bash
# Shut down and remove all containers, networks, and volumes
docker compose down -v

# Remove the images if you want to free disk space
docker rmi gitlab/gitaly:latest postgres:14-alpine 2>/dev/null || true
```

---

## Further Reading

- [Praefect documentation](https://docs.gitlab.com/ee/administration/gitaly/praefect.html)
- [Praefect failover procedure](https://docs.gitlab.com/ee/administration/gitaly/praefect.html#manual-failover)
- [Gitaly configuration reference](https://docs.gitlab.com/ee/administration/gitaly/reference.html)
- [M10 module — Praefect HA](../../m10-praefect-ha/README.md)
