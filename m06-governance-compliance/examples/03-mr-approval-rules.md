# MR Approval Rules Configuration Guide

This guide explains how to configure GitLab Merge Request approval rules to satisfy common compliance requirements, including separation of duties patterns for SOC 2, PCI DSS, and ISO 27001.

---

## Core Approval Settings

These settings are found at **Settings > Merge Requests > Merge Request Approvals** and apply to ALL merge requests in the project.

### Required Settings for Separation of Duties

| Setting | Location | Recommended Value | Compliance Rationale |
|---------|----------|------------------|---------------------|
| **Prevent approval by merge request author** | Project Settings > MR Approvals | ✓ Enabled | Author cannot self-approve; satisfies SOC 2 CC6.2 (separation of duties) |
| **Reset approvals when new commits are added** | Project Settings > MR Approvals | ✓ Enabled | Prevents approval bypass via "approve-then-sneak-a-commit"; CC6.6 |
| **Prevent users from modifying MR approval rules** | Project Settings > MR Approvals | ✓ Enabled | Prevents Maintainers from lowering the approval bar for their own MRs |
| **Require user password to approve** | Project Settings > MR Approvals | Optional | Enhances non-repudiation for regulated environments |
| **Remove all approvals when commits are added to source branch** | Project Settings > MR Approvals | ✓ Enabled | Synonym for "reset on new commits" — enable both |

---

## Approval Rule Configuration

Approval rules are created at **Settings > Merge Requests > Approval rules** and define who must approve and how many approvals are required.

### Rule 1: Standard Peer Review

```
Name:            "Peer Review"
Approvals:       2
Eligible approvers:
  - Group: @myorg/backend-engineers   (for backend changes)
  - OR any project member with Developer role or above
Target branch:   Any branch
```

**Purpose:** Basic code quality gate. Ensures at least two engineers have reviewed any change. Maps to general software quality practices.

### Rule 2: Security Team Review (for security-sensitive paths)

```
Name:            "Security Sign-off"
Approvals:       1
Eligible approvers:
  - Group: @myorg/security-team
Target branch:   main, release/*
Applies when:    MR changes files matching CODEOWNERS security patterns
                 (CODEOWNERS rule automatically triggers this)
```

**Purpose:** Ensures security team reviews changes to authentication, authorisation, cryptography, or dependency management code.

### Rule 3: Lead Engineer Sign-off

```
Name:            "Lead Engineer Approval"
Approvals:       1
Eligible approvers:
  - Group: @myorg/engineering-leads
Target branch:   main
```

**Purpose:** Ensures a senior engineer has approved changes before they reach production. Supports SOC 2 CC8.1 (change management).

### Rule 4: Compliance Officer Sign-off (for compliance pipeline changes)

```
Name:            "Compliance Officer Approval"
Approvals:       1
Eligible approvers:
  - Users: @compliance-officer, @deputy-compliance-officer
Target branch:   main
Applies to:      compliance/ directory (via CODEOWNERS)
```

**Purpose:** Any change to the compliance pipeline or policy files requires explicit sign-off from the compliance officer. Creates a named, non-repudiable audit trail.

---

## Separation of Duties Patterns

### Pattern 1: Classic 4-Eyes Principle

The most common pattern. Requires at least 2 people to approve any code change, and the author cannot be one of them.

```
Approvals required: 2
+ Prevent self-approval: enabled
+ Reset on new commits: enabled
```

This ensures that at minimum, 3 people have been involved: 1 author + 2 reviewers.

### Pattern 2: Role-Segregated Approval

For changes that cross team boundaries (e.g., a backend developer changing Terraform):

```
Rule A: "Developer Peer Review"
  - Approvals: 1
  - From: Developer team
  
Rule B: "Infrastructure Review"
  - Approvals: 1  
  - From: @myorg/infrastructure-team
  - Applies when: /infrastructure/** changed (via CODEOWNERS)
```

A change to both `backend/api.go` and `infrastructure/terraform/iam.tf` would require:
- 1 backend developer peer reviewer
- 1 infrastructure team member (triggered by CODEOWNERS)

### Pattern 3: Staged Approval for Production

For high-risk environments where production changes must pass through multiple approval levels:

```
For target branch: main
  
  Rule A: "Tech Lead" (1 approval from @engineering-leads)
  Rule B: "QA Signoff" (1 approval from @qa-team)
  
Settings:
  - Self-approval: disabled
  - Reset on commit: enabled
  - User cannot modify rules: enabled
```

### Pattern 4: Emergency Override

Some environments need a "break glass" procedure for emergency hotfixes:

```
Normal rule: "Standard Review" (2 approvals from @engineering-team)

Emergency rule: "Emergency Override" (1 approval from @engineering-directors)
  - This rule becomes available when MR is labelled "emergency-hotfix"
  - Approvals: 1 (from Director level only)
  - Target branch: hotfix/* and main
```

The emergency override must still satisfy "no self-approval" and generates Audit Events that can be reviewed post-incident.

---

## SOC 2 Controls Mapped to GitLab Approval Configurations

| SOC 2 Trust Service Criterion | Control Description | GitLab Configuration |
|------------------------------|--------------------|--------------------|
| **CC6.2** — Logical access is restricted to authorised users | Users only have access to systems they are authorised for | Role-based approval rules (Developers approve dev, Leads approve prod) |
| **CC6.3** — Changes to access require authorisation | Adding/removing approvers requires group Owner | Protect approval rules via "Prevent users from modifying MR approval rules" |
| **CC6.6** — Transmission integrity | Changes cannot be introduced after approval | "Reset approvals when new commits are added" |
| **CC6.7** — Restriction on authorised users | Separation of duties | "Prevent approval by merge request author" |
| **CC8.1** — Change management | Changes are authorised and tested before production | Minimum 2 approvals + tech lead sign-off + testing pipeline |
| **CC9.2** — Risk mitigation — vendor/partner | Third-party code reviewed | Dependency Scanning + security team approval rule for requirements changes |
| **A1.2** — System components protected from availability risks | Production changes tested thoroughly | All tests must pass before merge (required pipeline status) |

---

## API Configuration Reference

All of the above can also be configured programmatically via the GitLab REST API or Terraform GitLab Provider, enabling approval rules as code.

### GitLab API: Set Approval Rules

```bash
# Create an approval rule requiring 2 approvals from engineering group
curl --request POST \
  --header "PRIVATE-TOKEN: $GITLAB_TOKEN" \
  --header "Content-Type: application/json" \
  --data '{
    "name": "Peer Review",
    "approvals_required": 2,
    "user_ids": [],
    "group_ids": [42]
  }' \
  "https://gitlab.example.com/api/v4/projects/$PROJECT_ID/approval_rules"
```

### GitLab API: Configure Approval Settings

```bash
# Enable: prevent self-approval, reset on commit, prevent rule modification
curl --request PUT \
  --header "PRIVATE-TOKEN: $GITLAB_TOKEN" \
  --header "Content-Type: application/json" \
  --data '{
    "approvals_before_merge": 2,
    "reset_approvals_on_push": true,
    "disable_overriding_approvers_per_merge_request": true,
    "merge_requests_author_approval": false,
    "merge_requests_disable_committers_approval": true
  }' \
  "https://gitlab.example.com/api/v4/projects/$PROJECT_ID/approvals"
```

### Terraform: GitLab Approval Rules as Code

```hcl
resource "gitlab_project_approval_rule" "peer_review" {
  project            = gitlab_project.my_project.id
  name               = "Peer Review"
  approvals_required = 2
  group_ids          = [data.gitlab_group.engineering.id]
}

resource "gitlab_project_level_mr_approvals" "settings" {
  project                                        = gitlab_project.my_project.id
  reset_approvals_on_push                        = true
  disable_overriding_approvers_per_merge_request = true
  merge_requests_author_approval                 = false
  merge_requests_disable_committers_approval     = true
}
```

---

## Common Mistakes and How to Avoid Them

| Mistake | Impact | Correct Approach |
|---------|--------|-----------------|
| Approval rule with no eligible approvers | No one can approve → pipeline stuck | Always include a fallback group |
| Not enabling "Reset on new commits" | Developer can self-bypass by getting approval then pushing malicious commit | Always enable this setting |
| Allowing Maintainers to modify approval rules | Maintainer can lower bar for their own MR | Enable "Prevent users from modifying MR approval rules" |
| Setting approvals_required > group size | MR can never be approved → delivery blocked | Ensure required count < eligible group size, with buffer for leaves/holidays |
| Forgetting to protect CODEOWNERS itself | Developer can rewrite CODEOWNERS to remove themselves | Add CODEOWNERS to CODEOWNERS (requires platform + security approval) |
