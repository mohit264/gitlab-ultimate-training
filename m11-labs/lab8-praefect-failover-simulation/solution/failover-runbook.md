# Praefect Primary Failover Runbook

**Purpose:** Step-by-step procedure for safely failing over a Praefect primary Gitaly node in a production GitLab environment.

**Applies to:** GitLab 14.0+ with Praefect using `per_repository` election strategy.

**Last reviewed:** 2026-05  
**Runbook owner:** Platform Engineering / GitLab Administration Team

---

## Incident Classification

Use this runbook when:
- The primary Gitaly node is unreachable (hardware failure, OS crash, network partition)
- The primary Gitaly node is degraded (disk full, I/O errors causing write failures)
- A planned maintenance window requires temporarily removing the primary node

Do NOT use this runbook for:
- Praefect node failure (a different runbook applies — Praefect is stateless and can be restarted)
- PostgreSQL failure (a different runbook applies — restore PostgreSQL first, then reassess)
- Full cluster failure (all nodes unavailable) — requires recovery from backup

---

## Pre-Checks (Complete Before Any Failover Action)

### PC-1: Confirm Primary is Truly Unreachable

```bash
# Check Praefect's view of node health
sudo gitlab-ctl praefect dial-nodes

# Alternatively, directly test the Gitaly port from the Praefect node
nc -z <gitaly-primary-hostname> 8075
echo "Exit code: $?"  # 0 = port open, 1 = refused/timeout
```

**Expected before failover:** dial-nodes shows primary node as `UNAVAILABLE` for at least 2 consecutive checks (30+ seconds apart). A transient network blip should not trigger failover.

### PC-2: Check If Primary Will Come Back Soon

Before failing over, assess the likelihood of recovery:

| Condition | Action |
|-----------|--------|
| Primary node rebooting (maintenance) | Wait for reboot. Do NOT fail over — node will rejoin as secondary and catch up automatically |
| Primary OS crashed — expected to recover in < 15 min | Wait and monitor. Failover is disruptive |
| Primary disk full | Investigate. Clear space if possible before failover |
| Primary disk failure / hardware fault | Proceed to failover |
| Primary unreachable > 15 min with no recovery path | Proceed to failover |

### PC-3: Confirm Secondaries Are Healthy

```bash
sudo gitlab-ctl praefect dial-nodes
```

At least one secondary must show `OK` status. If all secondaries are also unavailable, you have a wider incident — do not proceed with failover.

### PC-4: Check Application Impact

```bash
# Is GitLab returning errors for git operations?
curl -s https://<gitlab-url>/api/v4/version
# Check for 503 responses or git operation errors in GitLab logs
sudo gitlab-ctl tail gitaly
sudo gitlab-ctl tail gitlab-rails/api_json.log | grep '"status":5'
```

---

## Dataloss Assessment

**This step is mandatory. Document the output before proceeding.**

```bash
# Run on any server that has access to Praefect config
sudo gitlab-ctl praefect dataloss --virtual-storage default

# Or directly with praefect binary:
sudo /opt/gitlab/embedded/bin/praefect \
  -config /var/opt/gitlab/praefect-config.toml \
  dataloss \
  --virtual-storage default
```

### Interpreting the Output

**Case A — No dataloss (safe failover):**

```
Virtual storage: default
  Repositories:
    @hashed/ab/cd/abcdef1234.git:
      Primary: gitaly-1
      In-sync storages:
        gitaly-2, gitaly-3
      Outdated storages:
        (none)
```

All secondaries are at the same generation as the primary. Proceed to safe failover.

**Case B — Dataloss (risky failover):**

```
Virtual storage: default
  Repositories:
    @hashed/ab/cd/abcdef1234.git:
      Primary: gitaly-1
      In-sync storages:
        gitaly-3
      Outdated storages:
        gitaly-2:
          Behind by 1 changes or less, if primary is unreachable
```

One or more secondaries are behind. This means the primary accepted a write that was not replicated before it went down. See the Decision Matrix below.

---

## Decision Matrix

| Dataloss assessment | Recent writes lost | Business impact | Recommended action |
|--------------------|--------------------|-----------------|-------------------|
| No dataloss | 0 bytes | None | Safe failover — proceed |
| < 1 write lost | ≤ 1 git push | Very low | Accept dataloss after approval from service owner |
| 1–10 writes lost | Up to 10 git pushes | Low–Medium | Accept dataloss with incident ticket; notify affected users |
| > 10 writes lost | Many git pushes | High | Attempt primary recovery first; failover is last resort |
| Primary partially reachable | Unknown | Unknown | Do NOT failover; troubleshoot network/disk first |

---

## Safe Failover Procedure (No Dataloss)

Use when the dataloss assessment shows all secondaries are in-sync.

### SF-1: Put GitLab into Maintenance Mode (Optional but Recommended)

Maintenance mode prevents new writes during the failover window.

```bash
# Via API
curl --request PUT \
  --header "PRIVATE-TOKEN: <admin-personal-access-token>" \
  --data "maintenance_mode=true" \
  --data "maintenance_mode_message=Scheduled storage failover in progress. Git operations temporarily unavailable." \
  "https://<gitlab-url>/api/v4/application/settings"
```

### SF-2: Confirm No New Writes Since Assessment

```bash
sudo gitlab-ctl praefect dataloss --virtual-storage default
# Must still show no dataloss. If dataloss now appears, re-evaluate.
```

### SF-3: Execute Failover

Praefect's `per_repository` election strategy does not have a single "promote primary" command. Instead, the election happens automatically when the old primary is detected as down and a secondary is confirmed in-sync.

Force the election by marking the current primary as unhealthy and triggering reconciliation:

```bash
# Check current primary per repository
sudo gitlab-ctl praefect list-untracked-repositories --virtual-storage default

# For each repository that needs a new primary assignment, Praefect will
# automatically elect an in-sync secondary as the new primary when it
# processes the next write request or reconciliation cycle.

# Trigger reconciliation immediately
sudo gitlab-ctl praefect reconcile --virtual-storage default --dry-run
sudo gitlab-ctl praefect reconcile --virtual-storage default
```

### SF-4: Verify New Primary Is Active

```bash
sudo gitlab-ctl praefect dial-nodes
sudo gitlab-ctl praefect dataloss --virtual-storage default
```

The formerly downed node should no longer appear as primary for any repositories.

### SF-5: Test a Write Operation

```bash
# Push a test commit to a known repository
git clone https://<gitlab-url>/<group>/<project>.git /tmp/failover-test
cd /tmp/failover-test
echo "failover test $(date)" >> failover-test.txt
git add failover-test.txt
git commit -m "Post-failover write test"
git push
```

### SF-6: Disable Maintenance Mode

```bash
curl --request PUT \
  --header "PRIVATE-TOKEN: <admin-personal-access-token>" \
  --data "maintenance_mode=false" \
  "https://<gitlab-url>/api/v4/application/settings"
```

---

## Accept-Dataloss Procedure (Risky Failover)

Use only when dataloss assessment shows unreplicated writes AND the primary cannot be recovered.

**This procedure permanently acknowledges data loss. Obtain approval from service owner and document the decision in an incident ticket before proceeding.**

### AD-1: Identify the Authoritative Storage

The authoritative storage is the secondary node that is most current (highest generation number).

```bash
# Identify which secondary is most current
sudo gitlab-ctl praefect dataloss --virtual-storage default
# Look for the secondary with the lowest "behind by" count
```

### AD-2: Accept Dataloss for Each Affected Repository

```bash
# For each affected repository (use the @hashed path from dataloss output)
sudo /opt/gitlab/embedded/bin/praefect \
  -config /var/opt/gitlab/praefect-config.toml \
  accept-dataloss \
  --virtual-storage default \
  --repository "@hashed/ab/cd/abcdef1234.git" \
  --authoritative-storage gitaly-2

# Repeat for each affected repository
```

### AD-3: Notify Affected Users

Query GitLab's audit event log or Git log on the affected repositories to identify which users made commits that were lost:

```bash
# Check the git log on the authoritative node for any missing commits
# (this requires git access to the Gitaly node)
git -C /var/opt/gitlab/git-data/repositories/@hashed/ab/cd/abcdef1234.git \
  log --oneline --since="1 hour ago"
```

---

## Post-Failover Verification

Complete all steps regardless of which failover path was taken.

### PV-1: Verify All Nodes Are Healthy

```bash
sudo gitlab-ctl praefect dial-nodes
# Expected: all reachable nodes show OK
```

### PV-2: Verify Replication Is Working

Push a commit (SF-5 above) and then verify it was replicated to all secondary nodes:

```bash
sudo gitlab-ctl praefect dataloss --virtual-storage default
# Expected: no dataloss for the test repository
```

### PV-3: Verify Former Primary (When It Recovers)

When the former primary node is brought back online, it will have a stale generation number. Praefect will detect this and queue catch-up replication automatically. Monitor:

```bash
# Watch replication queue drain
watch -n5 'sudo gitlab-ctl praefect dataloss --virtual-storage default'
```

### PV-4: Close the Incident

Document in the incident ticket:
- Time of primary failure detection
- Time failover decision was made
- Who authorized the failover
- Whether dataloss was accepted (and which repositories were affected)
- Time service was restored
- List of users who may have lost commits (if dataloss was accepted)

---

## Rollback Procedure

If the failover caused unexpected problems and the original primary recovers:

1. Do NOT run `accept-dataloss` if the original primary comes back with newer data.
2. Bring the original primary back online — Praefect will detect it and assess its generation number.
3. If the original primary has a higher generation than the current failover primary, you may have a split-brain situation. Consult GitLab Support before proceeding.
4. In most cases: let Praefect's reconciliation cycle run. It will replicate from whichever node has the highest generation to nodes that are behind.
5. To check which node has the highest generation:

```bash
# Query the Praefect PostgreSQL database
psql -U praefect -d praefect_production -c "
  SELECT storage, generation, verified_at
  FROM storage_repositories
  WHERE repository_id = (
    SELECT id FROM repositories
    WHERE relative_path = '@hashed/ab/cd/abcdef1234.git'
  )
  ORDER BY generation DESC;
"
```
