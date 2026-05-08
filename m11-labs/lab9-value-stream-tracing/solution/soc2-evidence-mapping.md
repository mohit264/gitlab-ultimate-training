# SOC 2 Evidence Mapping — GitLab Audit Events to Trust Service Criteria

**Purpose:** Reference table mapping GitLab audit event types to SOC 2 Trust Service Criteria (TSC). For each control, this table shows the audit event name, where to find it in GitLab, and what an auditor is looking for.

**SOC 2 Trust Service Criteria version:** 2017 (AICPA)  
**Scope:** Change Management (CC8), Logical Access (CC6), System Operations (CC7)

---

## How to Use This Table

During a SOC 2 audit, the auditor will request evidence that specific controls are operating effectively. For each control listed below:

1. Export the relevant audit events from GitLab (see `audit-event-export-guide.md`)
2. Filter the events to the audit period (typically the 12-month period under audit)
3. Provide the auditor with a sample of events (typically 25 samples for each control)
4. Explain what each event type means and how it demonstrates the control is operating

---

## CC6 — Logical and Physical Access Controls

### CC6.1 — The entity implements logical access security software, infrastructure, and architectures over protected information assets

| GitLab Audit Event | Event Location | Auditor Verification Question |
|-------------------|---------------|------------------------------|
| `user_created` | Group > Audit Events > filter by "Entity type: User" | Are new users provisioned through an approved process? |
| `user_access_level_changed` | Project/Group Audit Events | Are role changes documented and approved? |
| `user_added_to_group` | Group Audit Events | Are group memberships reviewed periodically? |
| `user_removed_from_group` | Group Audit Events | Are access removals timely (e.g., within 24h of offboarding)? |
| `two_factor_authentication_enabled` | Instance Audit Events | Is MFA enforced for privileged users? |

**What to export:**
```bash
# Get all user creation events for the audit period
curl --header "PRIVATE-TOKEN: $TOKEN" \
  "https://gitlab.com/api/v4/groups/$GROUP_ID/audit_events?entity_type=User&action=created&created_after=$PERIOD_START&per_page=100"
```

**Sample evidence statement for auditor:**
> "User provisioning in GitLab requires group owner approval. All user creation events (audit event type `user_created`) are recorded in the immutable audit log with the creating user's identity and timestamp. The attached CSV contains all 47 user creation events from the audit period. Each event has been cross-referenced against the approved access request tickets in our ticketing system."

---

### CC6.2 — Prior to issuing system credentials and granting system access, the entity registers and authorizes new internal and external users

| GitLab Audit Event | Event Location | Auditor Verification Question |
|-------------------|---------------|------------------------------|
| `user_created` with `source: admin` | Instance Audit Events | Are accounts created by an admin (approved path) or self-registered? |
| `group_member_added` with `access_level: developer` | Group Audit Events | Is Developer access only granted to authorized personnel? |
| `user_added_to_group` with `access_level: owner` | Group Audit Events | Is Owner access granted with appropriate approval? |

**Control evidence:** Show that no user has Owner or Maintainer access without a corresponding approval event in your change management system.

---

### CC6.3 — The entity authorizes, modifies, or removes access to data, software, functions, and other protected information assets based on approved access requests

| GitLab Audit Event | Event Location | Auditor Verification Question |
|-------------------|---------------|------------------------------|
| `member_access_level_changed` | Group/Project Audit Events | Are privilege escalations documented? |
| `protected_branch_updated` | Project Audit Events | Are branch protection changes authorized? |
| `group_deploy_token_created` | Group Audit Events | Are deploy tokens created with documented purpose? |
| `project_access_token_created` | Project Audit Events | Are project access tokens tracked? |

---

## CC7 — System Operations

### CC7.1 — To meet its objectives, the entity uses detection and monitoring procedures to identify (1) changes to configurations that result in the introduction of new vulnerabilities, and (2) susceptibilities to newly discovered vulnerabilities

| GitLab Audit Event / CI Artifact | Event Location | Auditor Verification Question |
|----------------------------------|---------------|------------------------------|
| SAST pipeline job result | CI/CD > Jobs > `sast` job status | Is automated security testing applied to every code change? |
| Dependency Scanning result | Security Dashboard / pipeline artifacts | Are known CVEs in dependencies detected automatically? |
| Secret Detection result | Security Dashboard | Is secret detection running in the CI pipeline? |
| `vulnerability_state_changed` | Security Dashboard Audit Events | Are detected vulnerabilities tracked and dispositioned? |
| `vulnerability_dismissed` with reason | Security Dashboard Audit Events | Are vulnerability dismissals documented with a business justification? |

**Control evidence:** Show that every MR pipeline that merges to the default branch includes at least SAST and Dependency Scanning jobs, and that all Critical/High findings have a triage decision (confirm, dismiss with reason, or issue created).

---

### CC7.2 — The entity monitors system components and the operation of those components for anomalies that are indicative of malicious acts, natural disasters, and errors affecting the entity's ability to meet its objectives

| GitLab Audit Event | Event Location | Auditor Verification Question |
|-------------------|---------------|------------------------------|
| `failed_login_attempt` (repeated) | Instance Audit Events | Are brute-force login attempts detected and responded to? |
| `user_impersonated_by` | Instance Audit Events | Are admin impersonation events logged and reviewed? |
| `deploy_key_added` | Project Audit Events | Are new deploy keys monitored? |
| `group_runner_registered` | Group Audit Events | Are new CI runners tracked and authorized? |

---

### CC7.4 — The entity responds to identified security incidents by executing a defined incident-management procedure

| GitLab Audit Event | Event Location | Auditor Verification Question |
|-------------------|---------------|------------------------------|
| `vulnerability_confirmed` | Project Security Audit Events | Are vulnerabilities confirmed (not just detected)? |
| `issue_created` linked to vulnerability | Security Dashboard | Are security findings tracked in the issue tracker? |
| `merge_request_created` for security fix | Project Audit Events | Are security fixes treated as priority MRs? |

---

## CC8 — Change Management

### CC8.1 — The entity authorizes, designs, develops or acquires, configures, documents, tests, approves, and implements changes to infrastructure, data, software, and procedures

This is the primary SOC 2 control that the issue-to-production workflow addresses.

| GitLab Audit Event | Event Location | What the Auditor Wants to See |
|-------------------|---------------|-------------------------------|
| `issue_created` | Project/Group Audit Events | **Change initiation:** Every production change begins as a documented issue with a business justification. Show: issue title, description, creator, creation timestamp. |
| `merge_request_created` | Project Audit Events | **Change documentation:** The MR documents what changed, why, and links to the originating requirement. Show: MR description, linked issue, target branch. |
| `push_commit` (to feature branch) | Project Audit Events | **Change isolation:** Code changes happen on feature branches, not directly on main. Show: branch name includes issue number (traceability), no direct pushes to protected branches. |
| `protected_branch_push_rejected` | Project Audit Events | **Enforcement:** Attempts to push directly to main are blocked. Show: any rejection events (even zero events proves no violations occurred). |
| `user_approved_merge_request` | Project Audit Events | **Peer review:** Changes are reviewed and approved by a party other than the author. Show: approver is different from the MR author. |
| `merge_request_merged` | Project Audit Events | **Authorized deployment:** Only approved changes are merged. Show: merge event has preceding approval event from a non-author. |
| Pipeline SAST result (artifact) | Pipeline Artifacts | **Security testing:** Automated security testing is applied to all changes before merge. |
| `issue_closed_by_merge_request` | Project Audit Events | **Traceability:** The deployed code change closes the originating requirement. Shows end-to-end traceability. |

**Key audit question — separation of duties:**

An auditor will specifically check that the MR author and MR approver are different people. Verify this from the audit log:

```python
# Script to verify separation of duties in MR approvals
import json

with open("audit-events.json") as f:
    events = json.load(f)

violations = []
mr_authors = {}  # mr_iid -> author_id
mr_approvals = {}  # mr_iid -> [approver_ids]

for event in events:
    details = event.get("details", {})
    if event.get("entity_type") == "MergeRequest":
        if "created" in str(event.get("action", "")):
            mr_authors[details.get("target_id")] = event["author_id"]
        if "approved" in str(event.get("action", "")):
            mr_id = details.get("target_id")
            if mr_id not in mr_approvals:
                mr_approvals[mr_id] = []
            mr_approvals[mr_id].append(event["author_id"])

for mr_id, approvers in mr_approvals.items():
    author = mr_authors.get(mr_id)
    if author and author in approvers:
        violations.append({
            "mr_id": mr_id,
            "author": author,
            "self_approved": True
        })

if violations:
    print(f"VIOLATION: {len(violations)} MR(s) were self-approved:")
    for v in violations:
        print(f"  MR #{v['mr_id']}: author {v['author']} approved their own MR")
else:
    print(f"OK: All {len(mr_approvals)} MRs were approved by a different user than the author")
```

---

## Evidence Completeness Checklist

Before submitting evidence to an auditor, verify:

- [ ] **Period coverage:** All audit event exports cover the full audit period (usually 12 months). Check the earliest and latest `created_at` timestamps in the export.
- [ ] **No gaps:** There are no unexplained gaps > 24 hours in the audit event stream. A gap may indicate the audit log was disabled or cleared.
- [ ] **Author consistency:** The `author_id` in audit events matches the user accounts in your identity provider (SSO provider, SCIM directory).
- [ ] **MFA status:** For events involving system changes (merge, deploy, approval), the authors have MFA enabled. Check via `GET /api/v4/users/:id` for `two_factor_enabled: true`.
- [ ] **Separation of duties:** No user both authored and approved an MR. (Script above, or manual spot-check.)
- [ ] **SAST on all merges:** Every MR that merged to the default branch during the period had a SAST pipeline that completed (even if findings were triaged). Show pipeline job data.
- [ ] **Vulnerability dispositions:** All Critical and High vulnerabilities detected during the period have a disposition in the Security Dashboard (confirmed → issue created, or dismissed with business justification).

---

## Audit Event Retention

GitLab retains audit events according to your plan and configuration:

| GitLab Plan | Default Retention | Maximum Retention |
|-------------|------------------|-------------------|
| Free | 7 days | 7 days |
| Premium | 12 months | 12 months |
| Ultimate | 12 months (UI) | Unlimited via API export + external SIEM |

**For SOC 2 compliance:** Export audit events to an external SIEM or object storage (S3/GCS) with immutable logging enabled. This ensures:
- Retention beyond GitLab's UI limit (24 months is common for SOC 2)
- Events cannot be modified by a GitLab administrator
- Chain of custody is maintained for legal proceedings

GitLab supports streaming audit events to external destinations via **Group > Settings > Audit Event Streaming** (Ultimate feature).
