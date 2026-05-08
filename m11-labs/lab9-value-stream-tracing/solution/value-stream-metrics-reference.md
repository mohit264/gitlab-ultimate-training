# GitLab Value Stream Analytics — Stage Reference

**Purpose:** Reference table for all GitLab Value Stream Analytics (VSA) built-in stages. Use this to interpret VSA output and identify where delays are occurring in your software delivery process.

**GitLab documentation:** [Value Stream Analytics](https://docs.gitlab.com/ee/user/group/value_stream_analytics/)

---

## Built-In Stage Definitions

GitLab provides six default stages in Value Stream Analytics. Custom stages can be added at the group level (Ultimate feature).

| Stage | Start Event | End Event | What It Measures |
|-------|-------------|-----------|-----------------|
| **Issue** | Issue created | Issue first associated with a milestone OR first added to a board list | How long it takes from idea capture to planning acceptance. Long durations indicate backlog triage bottlenecks. |
| **Plan** | Issue associated with a milestone OR added to a board | First commit to a branch that references the issue | How long it takes from acceptance into a sprint to the first line of code written. Long durations indicate unclear requirements or developer context-switching. |
| **Code** | First commit to a feature branch | Merge request created | How long developers spend writing code. This is the implementation time. If this is very short, developers may be making small incremental commits; if long, large batches. |
| **Review** | Merge request created | Merge request merged | How long code review takes. Long durations indicate bottlenecks in the review process: too few reviewers, overly large MRs, or slow CI pipelines blocking merge. |
| **Staging** | Merge request merged (deployment triggered) | Deployed to a production environment | How long it takes for merged code to reach production. Long durations indicate slow CD pipelines, manual approval gates, or infrequent deployment windows. |
| **Total** | Issue created | Deployed to production | The full cycle time from idea to production. This is the primary metric for delivery performance. |

---

## Stage Duration Interpretation

### Issue Stage

| Duration | Interpretation | Action |
|----------|---------------|--------|
| < 1 day | Healthy — issues are quickly triaged into planning | None needed |
| 1–5 days | Acceptable — standard sprint planning cycle | Monitor for trends |
| > 1 week | Backlog triage delay | Review your issue intake process; are issues sitting unreviewed? |
| > 1 month | Planning bottleneck | Investigate: are issues created but never assigned to a milestone? |

**How to reduce:** Implement a regular triage cadence (daily or weekly). Use labels like `~needs-triage` and `~ready-for-sprint` to track stage progression.

### Plan Stage

| Duration | Interpretation | Action |
|----------|---------------|--------|
| < 1 day | Excellent — developers start work immediately | None needed |
| 1–3 days | Normal — slight queue before developer picks up | Acceptable |
| > 1 week | Developers not starting planned work | Investigate: too much WIP? Blocked by dependencies? Unclear acceptance criteria? |

**How to reduce:** Limit WIP (work in progress) per developer. Ensure issues have clear acceptance criteria before they enter a sprint.

### Code Stage

| Duration | Interpretation | Action |
|----------|---------------|--------|
| < 2 hours | Small, focused change | Healthy |
| 2 hours – 2 days | Normal feature implementation | Healthy |
| > 3 days | Large change or developer blocked | Investigate: complexity? Dependencies? Blocked by infrastructure? |
| > 1 week | Problematic | Split the MR into smaller pieces; daily standups should catch this |

**How to reduce:** Enforce MR size limits (e.g., < 400 lines changed). Use feature flags to merge incomplete features without exposing them to users.

### Review Stage

| Duration | Interpretation | Action |
|----------|---------------|--------|
| < 4 hours | Excellent turnaround | |
| 4 hours – 1 day | Good | |
| 1–3 days | Starting to become a bottleneck | Add more reviewers or reduce reviewer load |
| > 3 days | Review bottleneck | Investigate: are reviewers too busy? Too few reviewers in CODEOWNERS? |

**How to reduce:**
- Reduce MR size (smaller MRs review faster)
- Ensure CI pipeline is fast (slow pipelines block the "ready to merge" signal)
- Add more reviewers to CODEOWNERS
- Use async review tools (GitLab review suggestions, inline suggestions)
- Set Review SLAs: e.g., all MRs must receive an initial review within 4 hours

### Staging Stage

| Duration | Interpretation | Action |
|----------|---------------|--------|
| < 15 minutes | Excellent — fast CD pipeline | |
| 15 min – 1 hour | Normal for multi-stage pipelines | |
| 1–4 hours | Pipeline is slow or has manual approval gates | Optimize pipeline; review if manual gates are necessary |
| > 4 hours | Significant delay | Investigate: deployment windows, manual approvals, slow integration tests |
| > 1 day | Deployment bottleneck | Daily releases are blocked; move toward on-demand deployment |

**How to reduce:**
- Automate deploy approvals where possible
- Use dynamic environments (review apps) to shift testing left
- Parallelize integration test suites
- Implement progressive delivery (canary/feature flags) to deploy more frequently with less risk

---

## Sample VSA Output Interpretation

Below is a representative VSA report output for a hypothetical team over a 30-day period:

```
Value Stream Analytics — Last 30 days — 24 MRs
═══════════════════════════════════════════════════════════════════════
Stage         Median    95th     New Items  Avg Items
─────────────────────────────────────────────────────────────────────
Issue         1.2 days  4.8 days   28          24
Plan          3.1 days  9.2 days   24          22
Code          6.3 hours 2.1 days   22          21
Review        14.2 hours 3.4 days  21          24
Staging       22 min    1.4 hours  24          24
Total         5.4 days  11.2 days  24          24
─────────────────────────────────────────────────────────────────────
```

**Diagnosis for this team:**

1. **Plan stage is the bottleneck** (3.1 days median). Issues sit for over 3 days after being added to a milestone before developers start coding. This suggests sprint planning is happening in large batches (weekly sprints) and developers have too much WIP.

2. **Review stage is elevated** (14.2 hours median). Given that Code stage is only 6.3 hours, code reviews are taking twice as long as writing the code. This is a common symptom of large MRs, slow CI, or insufficient reviewers.

3. **Staging is fast** (22 minutes). The CD pipeline is efficient. No action needed.

4. **Total cycle time is 5.4 days**. For context: world-class DevOps performers deliver changes in < 1 day; elite performers in < 1 hour. This team is in the "high performer" category by DORA metrics but has room to improve.

**Recommended actions:**
- Break the Plan bottleneck: move to smaller sprint increments (continuous flow rather than 2-week sprints)
- Break the Review bottleneck: enforce MR size limits and add a second reviewer in CODEOWNERS for the core backend team

---

## Custom Value Stream Stages (GitLab Ultimate)

GitLab Ultimate allows creating custom VSA stages beyond the six defaults. Custom stages are configured at the group level.

**Useful custom stages to add:**

| Custom Stage Name | Start Event | End Event | Why Useful |
|-------------------|-------------|-----------|-----------|
| Security Review | SAST scan triggered | SAST scan completed | Measure time spent on security scanning |
| Approval Wait | MR marked ready | MR approved | Isolate the approval wait from the total review time |
| QA Validation | MR merged | QA environment deployed | Measure QA environment lag |
| Production Deployment | Production deploy triggered | Deploy completed successfully | Measure deployment time precisely |

Custom stages can be added via: **Group > Analyze > Value Stream Analytics > Edit value stream > Add stage**.

---

## DORA Metrics Mapping

GitLab's DORA metrics (available in Analyze > CI/CD Analytics) complement VSA:

| DORA Metric | What It Measures | GitLab Source |
|-------------|-----------------|---------------|
| **Deployment Frequency** | How often you deploy to production | Deployment events to production environment |
| **Lead Time for Changes** | Time from first commit to production deploy | Combines Code + Review + Staging stages |
| **Change Failure Rate** | % of deployments causing incidents | Deployments correlated with incidents/rollbacks |
| **Time to Restore Service** | Time to recover from a production incident | Incident open time to close time |

Target ranges (2023 DORA State of DevOps Report):

| Performance Level | Deployment Frequency | Lead Time | Change Failure Rate | MTTR |
|-------------------|---------------------|-----------|--------------------|----|
| Elite | Multiple per day | < 1 hour | 0–5% | < 1 hour |
| High | 1/week–1/day | 1 day–1 week | 5–10% | < 1 day |
| Medium | 1/month–1/week | 1–6 months | 10–15% | 1 day–1 week |
| Low | < 6/year | > 6 months | 16–30% | > 6 months |
