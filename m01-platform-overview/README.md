# M01 — Platform Overview & DevSecOps Lifecycle

**Track:** Foundation | **Duration:** 45 min | **Level:** L1 — Awareness

---

## Learning Objectives

By the end of this module you will be able to:

1. Describe the eight stages of the GitLab DevSecOps lifecycle and what happens in each stage.
2. Explain the toolchain consolidation problem and how a single platform addresses it.
3. Articulate GitLab's internal data model: content-addressed objects and linked records.
4. Define Value Stream Management and explain how it differs from traditional sprint metrics.
5. Identify which GitLab tier is required to access specific lifecycle stages.

---

## 1. The Toolchain Problem

Before DevSecOps platforms existed, engineering organisations assembled pipelines from independent point tools:

```
Jira (plan) → GitHub (source) → Jenkins (build) → Nexus (artifact)
     → SonarQube (SAST) → Twistlock (container) → Artifactory (registry)
          → Spinnaker (deploy) → Datadog (monitor) → ServiceNow (govern)
```

Each arrow in that chain represents an **integration that must be built, maintained, upgraded, and secured separately**. The hidden costs:

| Cost Category | Description |
|---------------|-------------|
| Integration maintenance | API changes in one tool break downstream automations |
| Context loss | Traceability from commit to deployed artifact requires custom tooling |
| Security gaps | No single view of which deployed artifact contains a known CVE |
| Audit fragmentation | SOC 2 evidence spans 6–10 separate tool dashboards |
| Toil | Platform engineers spend 30–40% of time on glue code, not capabilities |

GitLab's value proposition is the elimination of this integration burden. Every object — issue, commit, pipeline run, security finding, deployment — lives in one database with first-class relationships between them.

---

## 2. The DevSecOps Lifecycle

GitLab organises the software delivery lifecycle into eight stages. The diagram below shows the flow with the primary GitLab feature area that serves each stage.

```
  ┌─────────────────────────────────────────────────────────────────────────┐
  │                   GitLab DevSecOps Lifecycle                             │
  └─────────────────────────────────────────────────────────────────────────┘

  ┌──────────┐    ┌──────────┐    ┌──────────┐    ┌──────────┐
  │  PLAN    │───▶│  CREATE  │───▶│  VERIFY  │───▶│  SECURE  │
  │          │    │          │    │          │    │          │
  │ Issues   │    │ Web IDE  │    │ Pipelines│    │ SAST     │
  │ Epics    │    │ MR/CR    │    │ Unit Test│    │ DAST     │
  │ Boards   │    │ Branching│    │ Coverage │    │ Dep Scan │
  │ Roadmaps │    │ Code Rev │    │ Linting  │    │ Secret   │
  │ OKRs     │    │ Duo AI   │    │ DAG/CI   │    │ Cont Scan│
  └──────────┘    └──────────┘    └──────────┘    └──────────┘
                                                        │
  ┌──────────┐    ┌──────────┐    ┌──────────┐         │
  │  GOVERN  │◀───│ MONITOR  │◀───│  DEPLOY  │◀────────┘
  │          │    │          │    │          │
  │ Compliance│   │ Metrics  │    │ Envs     │
  │ Audit Log│    │ Tracing  │    │ Feature  │
  │ Policies │    │ Alerting │    │  Flags   │
  │ CODEOWNER│    │ Incidents│    │ Releases │
  │ Frameworks│   │ Error    │    │ Canary   │
  └──────────┘    └──────────┘    └──────────┘

  Direction of flow: Plan → Create → Verify → Secure → Deploy → Monitor → Govern
  Feedback loops exist at every stage (not shown for clarity)
```

### Stage Descriptions

#### Plan
Where work is defined and prioritised. Key features: **Issues**, **Epics**, **Milestones**, **Boards**, **Roadmaps**, **OKRs** (Ultimate). The Plan stage is where GitLab's value stream data originates — cycle time tracking begins when an issue transitions from Open to In Progress.

#### Create
Where code is written, reviewed, and merged. Key features: **Branches**, **Merge Requests**, **Code Review** (inline comments, suggestion blocks), **Web IDE**, **Remote Development Workspaces**, and **GitLab Duo Code Suggestions**. The MR is GitLab's fundamental unit of collaboration — it links a commit range to an issue, a pipeline run, a security report, and a deployment.

#### Verify
Where automated quality gates run. Key features: **CI Pipelines** (YAML-defined), **Unit/Integration Testing**, **Code Coverage**, **JUnit Reports**, **Test Analytics**, **Merge Trains**. This is where the `.gitlab-ci.yml` file lives and executes.

#### Secure
Where security scans are embedded in the pipeline. Key features: **SAST**, **DAST**, **Dependency Scanning**, **Container Scanning**, **Secret Detection**, **License Compliance**, **SBOM**. Critically, security results are stored as first-class objects in the GitLab database — not just log output — so they can be queried, trended, and enforced via policy.

#### Deploy
Where tested artifacts are promoted to environments. Key features: **Environments** (with deployment history), **Review Apps**, **Feature Flags**, **Release Coordination**, **Canary Deployments**, **Progressive Delivery**. Every deployment is linked to the pipeline run, the MR, and the commit — full provenance.

#### Monitor
Where production health is observed. Key features: **Metrics** (Prometheus integration), **Distributed Tracing** (OpenTelemetry), **Error Tracking** (Sentry-compatible), **Incident Management**, **On-call Schedules**, **Alerts**. Incidents can be linked directly back to the MR that introduced the regression.

#### Govern
Where policy and compliance are enforced across the organisation. Key features: **Compliance Frameworks**, **Compliance Pipelines**, **Security Policies** (Scan Execution, MR Approval), **Audit Events**, **CODEOWNERS**, **MR Approval Rules**, **Vulnerability Reports**. This stage closes the feedback loop — governance data flows back to influence Plan priorities.

---

## 3. GitLab as a Content-Addressed Linked Record System

To understand why GitLab can provide end-to-end traceability where tool assemblies cannot, you need to understand its internal data model.

### Content Addressing (inherited from Git)
Every file, tree, commit, and tag in a Git repository is identified by the SHA-1 (or SHA-256 in newer Git) hash of its content. Two files with identical content share one object. A commit's ID is a hash of its content **plus** the hash of its parent commit — creating an immutable linked list that cannot be tampered with without changing all downstream hashes.

```
blob a1b2c3   ← hash of file content
tree d4e5f6   ← hash of (list of blob hashes + filenames)
commit 7g8h9i ← hash of (tree hash + parent hash + author + message)
```

### Linked Records (GitLab's application layer)
On top of Git objects, GitLab's Rails application maintains relational records that cross-reference each other:

```
Issue #42
  └─▶ MR !88 (closes #42)
        └─▶ Pipeline #1234 (triggered by push to MR branch)
              ├─▶ SAST Report (linked to Pipeline #1234)
              │     └─▶ Vulnerability Record V-001 (persistent, survives pipeline deletion)
              ├─▶ Container Scan Report
              └─▶ Deployment #56 (to staging, from Pipeline #1234)
                    └─▶ Environment: staging (with full deployment history)
```

This linkage means:
- You can answer "which deployment introduced CVE-2024-1234?" without any custom tooling.
- Audit logs record "User X merged MR !88 which was associated with Pipeline #1234 which included SAST scan with 0 critical findings" — all in one query.
- Compliance evidence packages can be generated programmatically from the GitLab API.

---

## 4. Value Stream Management

A **Value Stream** is the end-to-end sequence of activities required to deliver value to a customer, from idea to deployed feature. Value Stream Management (VSM) in GitLab measures the time spent in each stage of that sequence.

### Key Metrics

| Metric | Definition | Good Target |
|--------|-----------|-------------|
| Lead Time | Time from issue creation to production deployment | < 1 week |
| Cycle Time | Time from first commit to production deployment | < 1 day |
| Deployment Frequency | How often code is deployed to production | Multiple per day |
| Change Failure Rate | % of deployments causing an incident | < 5% |
| Time to Restore | Time to restore service after an incident | < 1 hour |

These are the four DORA (DevOps Research and Assessment) metrics. GitLab Ultimate calculates these automatically from pipeline and deployment data — no manual instrumentation required.

### Value Stream Analytics vs Sprint Metrics
Sprint velocity measures how much work a team completes per sprint. VSM measures how long value waits in queues between activities. A team with high velocity but low deployment frequency has a delivery bottleneck *after* the sprint — VSM reveals this; sprint metrics do not.

---

## 5. Tier Availability Summary

| Lifecycle Stage | Free | Premium | Ultimate |
|----------------|------|---------|---------|
| Plan | Issues, Boards | Roadmaps, Milestones | OKRs, VSM Analytics |
| Create | Git, MRs, Basic CI | Multi-project pipelines | Duo Code Suggestions |
| Verify | Basic CI/CD | Parent-child pipelines | |
| Secure | Secret Detection (basic) | — | Full 7-scanner suite |
| Deploy | Environments | Deploy boards | Feature flags (adv.) |
| Monitor | Basic metrics | — | On-call mgmt |
| Govern | — | Required approvals | Compliance frameworks |

---

## Knowledge Check Questions

**Q1 (L2):** A developer pushes a commit, a pipeline runs, SAST finds a high-severity vulnerability, and the MR is blocked. Three months later, the vulnerability is triaged as "accepted risk" and the MR merges. Six months after that, a compliance auditor asks: "Show me every MR merged with accepted-risk vulnerabilities in the last year." How does GitLab's data model make this query possible without any custom tooling?

> **Answer:** Because GitLab stores vulnerability findings as persistent database records (not just pipeline log output), and each finding is linked to the pipeline, which is linked to the MR, which is linked to the commit. The vulnerability status ("accepted risk") is a field on the Vulnerability record. The Audit Log records the status change event. A query against the Vulnerability Report filtered by state="accepted" and merged MRs within a date range returns exactly what the auditor needs from native GitLab UI or the REST/GraphQL API.

**Q2 (L2):** What is the difference between Lead Time and Cycle Time in GitLab's Value Stream Analytics, and why does the distinction matter for identifying bottlenecks?

> **Answer:** Lead Time measures from issue creation to production deployment — it includes the planning/backlog phase. Cycle Time measures from first commit to production deployment — it excludes planning. If Lead Time is 3 weeks but Cycle Time is 2 days, the bottleneck is in planning/prioritisation, not engineering execution. If both are high, the bottleneck is in the delivery pipeline itself.

**Q3 (L3):** A company is evaluating whether to migrate from their current toolchain (GitHub + Jenkins + Snyk + Jira + PagerDuty) to GitLab. The CTO asks: "We already have working integrations — what does consolidation actually buy us beyond licensing simplicity?" Provide three concrete technical arguments.

> **Answer:** (1) **Traceability without custom code:** Today, linking a Jira ticket to a Jenkins build to a Snyk finding requires webhooks, custom scripts, and field mapping maintenance. In GitLab, these relationships are first-class database foreign keys. When Jenkins or Snyk release a breaking API change, your glue code breaks; in GitLab it does not. (2) **Security policy enforcement as code:** GitLab Scan Execution Policies and MR Approval Policies are YAML stored in a security policy project — version-controlled, reviewed, auditable, and applied to groups/projects atomically. Replicating this with Snyk + GitHub branch protection rules requires multiple tools, manual synchronisation, and no single audit trail. (3) **DORA metrics without instrumentation:** GitLab calculates Deployment Frequency, Lead Time for Changes, Change Failure Rate, and Time to Restore natively from pipeline and incident data. Replicating this across Jira + Jenkins + PagerDuty requires a custom data warehouse and ETL pipeline.

**Q4 (L2):** Which DevSecOps lifecycle stage is the primary consumer of data produced by the Secure stage, and what is the key mechanism GitLab uses to feed security findings back into the workflow?

> **Answer:** The **Govern** stage is the primary consumer — it uses persistent vulnerability records produced by Secure-stage scanners to drive security policies (MR Approval Policies that block merges based on vulnerability severity), compliance pipeline enforcement, and audit event generation. The key mechanism is that scanner output is parsed from SAST/DAST/etc. JSON reports into the GitLab vulnerability database, making findings queryable and policy-enforceable rather than just log text.

**Q5 (L3):** Explain why embedding security scanning in the CI pipeline (Shift Left) produces better outcomes than running equivalent scans in a dedicated security team's tooling after deployment.

> **Answer:** Three reasons: (1) **Context proximity** — a developer who sees a SAST finding seconds after writing the vulnerable line can fix it immediately with full mental context. The same finding reported two weeks later (after deployment) requires context reconstruction and often a full branch/hotfix cycle. (2) **Feedback loop velocity** — in the pipeline, the fix-and-verify cycle takes minutes. Post-deployment, it takes days to weeks. Compounded over hundreds of findings per quarter, the aggregate cycle time difference is enormous. (3) **Responsibility allocation** — when security is embedded in the pipeline owned by the development team, developers own remediating findings. When security is a separate post-deployment gate, it creates adversarial dynamics between security and development teams and incentivises "throwing code over the wall."

---

*Next module: [M02 — GitLab Architecture & Deployment Models](../m02-architecture/README.md)*
