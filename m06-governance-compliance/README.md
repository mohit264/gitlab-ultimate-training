# M06 — Governance, Compliance & Audit

**Track:** Core Platform | **Duration:** 75 min | **Level:** L3 — Applied

---

## Learning Objectives

By the end of this module you will be able to:

1. Explain the GitLab Compliance Framework and how it differs from project-level security configuration.
2. Configure a Compliance Pipeline and explain why project maintainers cannot override it.
3. Describe the CODEOWNERS file syntax and implement a realistic CODEOWNERS configuration.
4. Configure MR approval rules including separation of duties patterns.
5. Identify which GitLab Audit Events are relevant for SOC 2 Type II evidence packages.
6. Describe how to export and package compliance evidence.

---

## 1. Compliance Frameworks

A **Compliance Framework** is a group-level label that can be applied to projects to indicate they fall under a specific compliance programme (e.g., "SOC 2", "PCI DSS", "HIPAA"). More importantly, a Compliance Framework can have a **Compliance Pipeline** attached to it.

```
Group Level
│
├── Compliance Framework: "SOC2-Production"
│     │
│     ├── Compliance Pipeline: compliance/soc2-pipeline.yml
│     │   (mandatory scans that cannot be overridden)
│     │
│     └── Applied to projects:
│           ├── backend-api (has "SOC2-Production" framework)
│           ├── frontend-app (has "SOC2-Production" framework)
│           └── payment-service (has "SOC2-Production" framework)
│
└── Other projects (no framework applied)
```

### How Compliance Frameworks Enforce Separation of Duties

The key property of a Compliance Pipeline is that **project maintainers cannot override or disable it**. Here is why this matters:

- Without Compliance Pipelines: A developer with Maintainer role could modify `.gitlab-ci.yml` to remove security scans, push the change, and the unscannd code could reach production.
- With Compliance Pipelines: The compliance pipeline is defined in a separate project that project maintainers do not have write access to. It is attached at the group level. The security team owns the compliance pipeline project.

### Compliance Pipeline Execution

When a project has a Compliance Framework with an attached Compliance Pipeline:
1. The project's normal `.gitlab-ci.yml` runs as usual
2. **Additionally**, the Compliance Pipeline runs as a separate, mandatory pipeline
3. The Compliance Pipeline injects required security jobs that run regardless of the project CI

This is different from simply including security templates in the project CI — a maintainer could remove those includes. The Compliance Pipeline is outside their control.

---

## 2. CODEOWNERS

The `CODEOWNERS` file defines which users or groups must approve changes to specific files or directories. When a file that has a code owner is changed in a merge request, the code owner(s) are automatically added as required approvers.

### Syntax

```
# CODEOWNERS syntax:
# <pattern>    @user    @group/subgroup    @user @another-user

# Pattern rules:
#   /           Matches the root of the repository
#   *           Wildcard (any file in that directory level)
#   **          Matches any path (recursive)
#   !           Negation (exclude from pattern above)

# Default owners (applies to any file not covered by a more specific rule)
*               @platform-team

# Directory-specific owners
/backend/       @backend-leads
/frontend/      @frontend-leads

# Specific files
/CODEOWNERS     @platform-team @security-team
/.gitlab-ci.yml @platform-team

# Specific file types
*.tf            @infrastructure-team
*.sol           @blockchain-security-team

# Nested groups
/docs/          @docs-team @technical-writers
```

### Important Behaviours

- The **last matching rule** takes precedence (unlike gitignore, where the first match wins).
- Code owners are added as **required approvers** when their files are changed.
- Code owner approval is a **different setting** from required approvals count — both can be required simultaneously.
- The CODEOWNERS file must be in the repository root, `docs/`, or `.gitlab/` directory.

---

## 3. MR Approval Rules

MR Approval Rules define how many approvals are required before a merge request can be merged, and who can provide those approvals.

### Approval Rule Types

| Rule Type | Description | Use Case |
|-----------|-------------|---------|
| Regular rule | N approvals from any eligible user | Standard peer review |
| Code owner rule | Approval from file owners when their files changed | Technical ownership |
| Security approvals | N approvals when security findings exist | DevSecOps gate |
| External status check | External system must return "approved" | Integration with ITSM/Change management |

### Separation of Duties Pattern

The most important compliance pattern is **author ≠ approver**. Configure this in:
Settings > Merge Requests > Merge Request Approvals:
- [x] Prevent approval by merge request author
- [x] Reset approvals when new commits are added
- [x] Prevent users from modifying MR approval rules

These three settings together prevent:
- A developer from approving their own code
- Pushing additional commits after approval to sneak in changes
- Developers lowering the approval bar for their own MR

---

## 4. Audit Events

GitLab records an Audit Event for significant security and compliance-relevant actions. These events are written to the Audit Event log and can be:
- Viewed in the UI (Admin > Monitoring > Audit Events)
- Exported as JSON or CSV
- Streamed to a SIEM via GitLab's Audit Event Streaming feature (Ultimate)

### SOC 2 Relevant Audit Events

| Event Category | Specific Events | SOC 2 Control |
|---------------|----------------|---------------|
| Authentication | User login, failed login, MFA enabled/disabled | CC6.1 |
| Access Control | User added/removed from group, role changes | CC6.2, CC6.3 |
| Repository | Protected branch modified, force push | CC6.6 |
| Merge | MR merged, approval rules changed, approval given | CC6.2, CC8.1 |
| Security Findings | Vulnerability dismissed, vulnerability created as issue | CC7.3 |
| Pipeline | Security policy created/modified/deleted | CC6.1 |
| Compliance | Compliance framework applied/removed | CC2.1 |
| Secrets | CI variable created/deleted | CC6.1 |
| Settings | Project settings changed, MR approval rules changed | CC6.1 |

---

## 5. SOC 2 Evidence Package

A SOC 2 Type II audit covers a 6–12 month period and requires evidence that controls were operating effectively throughout that period. From GitLab, the relevant evidence includes:

```
soc2-evidence-package/
├── access-control/
│   ├── user-access-report.csv          # All users with access during period
│   ├── role-changes-audit-log.json     # Audit log filtered for role changes
│   └── protected-branches-config.md   # Screenshot/export of branch protections
│
├── change-management/
│   ├── merged-mrs-audit-log.json       # All MRs merged during period
│   ├── mr-approval-config.md           # Screenshot of approval rule configuration
│   └── codeowners-history.md           # CODEOWNERS changes during period
│
├── security-scanning/
│   ├── vulnerability-report-start.json # Vulnerability state at period start
│   ├── vulnerability-report-end.json   # Vulnerability state at period end
│   ├── scan-execution-policies.yml     # Policy configuration (version controlled)
│   └── pipeline-runs-with-security.csv # Evidence scans ran on every MR
│
└── incident-response/
    ├── security-incidents.json          # Any security incidents during period
    └── vulnerability-remediation.json  # SLA compliance for critical findings
```

---

## Knowledge Check Questions

**Q1 (L3):** A project maintainer claims they can disable mandatory security scans on their project to speed up pipelines. If a Compliance Framework with a Compliance Pipeline is applied to their project, is this claim true? Explain the technical enforcement mechanism.

> **Answer:** False. The Compliance Pipeline is defined in a separate Security Policy Project that the project maintainer does not have write access to. The Compliance Pipeline is attached at the **group level** by the group Owner. When the project's pipeline runs, GitLab additionally runs the Compliance Pipeline as a separate, mandatory pipeline. The maintainer can modify their own `.gitlab-ci.yml` freely, but cannot affect the Compliance Pipeline execution. The only person who can modify the Compliance Pipeline is someone with write access to the Security Policy Project (typically the security or platform team).

**Q2 (L2):** A CODEOWNERS file has these two rules (in this order): `* @platform-team` followed by `/backend/ @backend-leads`. A developer opens an MR that modifies `backend/api/auth.py`. Which user(s) are required approvers and why?

> **Answer:** `@backend-leads` are the required approvers. In CODEOWNERS, the **last matching rule** wins (the opposite of gitignore). The file `backend/api/auth.py` matches both `*` (the default rule) and `/backend/` (the specific rule). Since `/backend/` comes later in the file, it takes precedence. Only `@backend-leads` are required approvers — `@platform-team` is not required for this MR unless CODEOWNERS also has an additional rule that explicitly includes them (e.g., for the CODEOWNERS file itself).

**Q3 (L3):** A developer with Maintainer role opens an MR, gets approval from a colleague, then pushes an additional commit with a subtle security change after the approval. Describe the GitLab configuration that prevents this bypass and the specific settings involved.

> **Answer:** Enable "Reset approvals when new commits are added" in Settings > Merge Requests > Merge Request Approvals. When this is enabled, pushing any new commit to an approved MR removes all existing approvals — the approver must re-review and re-approve the updated MR. To completely prevent the Maintainer from disabling this setting, also enable "Prevent users from modifying approval rules in merge requests" — this locks the approval rule configuration at the project level and prevents even Maintainers from lowering the approval bar for their own MR. Additionally, "Prevent approval by merge request author" ensures the author cannot self-approve.

**Q4 (L2):** An auditor asks for evidence that SAST scans ran on every MR merged to main during the past 6 months. How would you extract this evidence from GitLab? What specific data source contains this information?

> **Answer:** Two approaches: (1) Use the GitLab API endpoint `GET /projects/:id/pipelines` filtered by `scope=finished` and `ref=main` for the date range, then for each pipeline, check `GET /projects/:id/pipelines/:pipeline_id/jobs` for jobs that include SAST scanner jobs. (2) Export the **Pipeline Job Artifacts** metadata and filter for `artifact_reports.sast` entries — GitLab stores the presence of security reports as metadata. Additionally, the Audit Event log records pipeline completions with security report attachments. For ongoing evidence, consider configuring **Audit Event Streaming** to a SIEM — this gives a real-time, tamper-proof audit trail that is not dependent on querying GitLab retroactively.

**Q5 (L3):** What is the difference between a GitLab Compliance Framework and an MR Approval Policy? Could you achieve the same outcome as a Compliance Pipeline using only MR Approval Policies? Why or why not?

> **Answer:** A **Compliance Framework** (with Compliance Pipeline) ensures that **specific CI jobs run** during the pipeline — it enforces the execution of security scans. An **MR Approval Policy** enforces that **MRs cannot merge** if certain conditions are met — it enforces a human or automated gate before merge. They are complementary, not interchangeable: you cannot replace a Compliance Pipeline with an MR Approval Policy because the policy only blocks the merge, it doesn't ensure the scan was actually performed. A malicious maintainer could delete the SAST job from the project CI (no scan runs), and the MR Approval Policy would not fire (no findings reported → no block). The Compliance Pipeline is the enforcement mechanism that guarantees the scan runs; the MR Approval Policy then operates on the results of that scan to enforce the merge gate.

---

*See also:*
- *[01-compliance-pipeline.yml](./examples/01-compliance-pipeline.yml)*
- *[02-CODEOWNERS](./examples/02-CODEOWNERS)*
- *[03-mr-approval-rules.md](./examples/03-mr-approval-rules.md)*

*Next module: [M07 — GitLab Duo](../m07-gitlab-duo/README.md)*
