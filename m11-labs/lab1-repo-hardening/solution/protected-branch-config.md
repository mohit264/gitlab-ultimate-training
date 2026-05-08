# Lab 1 Solution: Protected Branch Configuration Reference

This document provides the exact configuration settings for Lab 1, with both UI instructions and API equivalents.

---

## Branch Protection Settings

### UI Configuration

**Path:** Settings > Repository > Protected branches

| Setting | Value | Why |
|---------|-------|-----|
| Branch | `main` | Protect the production branch |
| Allowed to push | No one | All changes must go through MR |
| Allowed to merge | Developers + Maintainers | Both roles can create/merge MRs |
| Allowed to force push | OFF | Prevents history rewriting |
| Code owner approval required | ON | CODEOWNERS enforcement |

### API Equivalent

```bash
# Variables
PROJECT_ID="your-project-id"  # Find in Project > Settings > General
TOKEN="your-personal-access-token"
GITLAB_URL="https://gitlab.com"

# Create protected branch (or update existing)
curl --request POST \
  --header "PRIVATE-TOKEN: $TOKEN" \
  --header "Content-Type: application/json" \
  --data '{
    "name": "main",
    "push_access_level": 0,          
    "merge_access_level": 40,        
    "allow_force_push": false,
    "code_owner_approval_required": true
  }' \
  "$GITLAB_URL/api/v4/projects/$PROJECT_ID/protected_branches"

# Access level values:
# 0  = No one
# 30 = Developers
# 40 = Maintainers
# 60 = Admins
```

### GitLab Terraform Provider

```hcl
resource "gitlab_branch_protection" "main" {
  project                      = "mygroup/hardened-app"
  branch                       = "main"
  push_access_level            = "no one"
  merge_access_level           = "developer"
  allow_force_push             = false
  code_owner_approval_required = true
}
```

---

## MR Approval Rules

### UI Configuration

**Path:** Settings > Merge Requests > Merge request approvals

**Approval Rules:**

| Rule Name | Approvals Required | Eligible Approvers |
|-----------|-------------------|-------------------|
| Peer Review | 2 | Any project member with Developer+ role |
| Code Owner | 1 | Automatically from CODEOWNERS file |

**Approval Settings:**

| Setting | Value | Reason |
|---------|-------|--------|
| Prevent approval by MR author | ON | Author cannot self-approve (separation of duties) |
| Reset approvals on new commits | ON | Prevents post-approval code injection |
| Prevent users from modifying approval rules | ON | Developers cannot lower the bar |
| Require user password to approve | Optional | Enables non-repudiation |

### API Equivalent

```bash
# Set project-level approval settings
curl --request PUT \
  --header "PRIVATE-TOKEN: $TOKEN" \
  --header "Content-Type: application/json" \
  --data '{
    "approvals_before_merge": 2,
    "reset_approvals_on_push": true,
    "disable_overriding_approvers_per_merge_request": true,
    "merge_requests_author_approval": false,
    "merge_requests_disable_committers_approval": false
  }' \
  "$GITLAB_URL/api/v4/projects/$PROJECT_ID/approvals"

# Create an approval rule (group-based)
# First, get the group ID
GROUP_ID=$(curl -s --header "PRIVATE-TOKEN: $TOKEN" \
  "$GITLAB_URL/api/v4/groups?search=your-group-name" | jq '.[0].id')

# Create the approval rule
curl --request POST \
  --header "PRIVATE-TOKEN: $TOKEN" \
  --header "Content-Type: application/json" \
  --data "{
    \"name\": \"Peer Review\",
    \"approvals_required\": 2,
    \"group_ids\": [$GROUP_ID]
  }" \
  "$GITLAB_URL/api/v4/projects/$PROJECT_ID/approval_rules"
```

---

## CODEOWNERS Configuration

### Syntax Summary

```
# Matches any file (default owner)
*                       @username

# Matches all files in a directory (recursive)
/src/                   @backend-team

# Matches specific file
/.gitlab-ci.yml         @platform-team

# Multiple owners (ALL must approve)
/security/              @security-team @ciso

# Wildcard: matches any .tf file anywhere
*.tf                    @infrastructure-team
```

### Verification Commands

```bash
# Test that CODEOWNERS is parsed correctly
# GitLab provides an API to check if a user is a CODEOWNER for a path
curl --header "PRIVATE-TOKEN: $TOKEN" \
  "$GITLAB_URL/api/v4/projects/$PROJECT_ID/codeowners?ref=main&path=src/auth/login.py"
```

---

## Verification: Testing the Controls

### Test 1: Direct Push Blocked

```bash
git checkout main
git pull origin main
echo "Direct push test" >> README.md
git add README.md
git commit -m "test: direct push (expect rejection)"
git push origin main

# Expected output:
# remote: GitLab: You are not allowed to push code to protected branches.
# To https://gitlab.com/...
# ! [remote rejected] main -> main (pre-receive hook declined)
# error: failed to push some refs to 'https://gitlab.com/...'
```

### Test 2: MR Requires Approvals

```bash
git checkout -b test-feature
echo "Test feature" > feature.txt
git add feature.txt
git commit -m "feat: test feature"
git push -u origin test-feature
```

Create an MR from `test-feature` → `main` in the UI.

Expected MR widget shows:
```
Approvals
  ✗ Peer Review: 0 of 2 approvals
  ✗ Code Owners: Approval from code owners required
  
  [Merge] button is greyed out
```

### Test 3: Self-Approval Blocked

Log in as the MR author (or try in the same session). Go to the MR and click "Approve."

Expected result: The approve button is disabled or shows "You cannot approve your own merge request."

---

## Common Troubleshooting

| Issue | Resolution |
|-------|-----------|
| `code_owner_approval_required` not available | Requires Ultimate tier. Check your namespace tier. |
| CODEOWNERS not taking effect | Ensure the file is at root, `docs/`, or `.gitlab/`. Check for syntax errors (use `@` prefix for groups/users). |
| Approval rule not showing in MR | Check that the eligible approvers list includes active users. Disabled users don't count. |
| Cannot set "No one" for push | Ensure you are an Owner or Admin, not just a Maintainer. |
