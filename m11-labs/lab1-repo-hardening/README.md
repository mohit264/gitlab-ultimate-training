# Lab 1 — Repository Hardening

**Duration:** 60 minutes | **Level:** L3 — Applied | **Prerequisite:** M03, M06

---

## Objective

Configure a GitLab project with enterprise-grade repository security controls:
- Protected branches preventing direct pushes to main
- CODEOWNERS enforcing file-level ownership
- MR approval rules implementing separation of duties
- Verification that the controls cannot be bypassed

---

## Step 1: Create the Project

1. Navigate to your training group (`devsecops-training-<yourname>`)
2. Click **New Project** > **Create blank project**
3. Configure:
   - **Project name:** `hardened-app`
   - **Visibility:** Private
   - **Initialize with README:** ✓ (checked)
4. Click **Create project**

You now have a project with a single commit on the `main` branch.

---

## Step 2: Create a `develop` Branch

```bash
# Clone the repository (replace with your actual URL)
git clone https://gitlab.com/<yourgroup>/hardened-app.git
cd hardened-app

# Create and push the develop branch
git checkout -b develop
echo "# Develop branch initial file" > DEVELOP.md
git add DEVELOP.md
git commit -m "chore: initialise develop branch"
git push -u origin develop
```

---

## Step 3: Protect the `main` Branch

Configure branch protection rules so that:
- No one can push directly to main (all changes must come via MR)
- Force pushes are not allowed
- Branch cannot be deleted

### Via UI:
1. Go to **Settings > Repository > Protected branches**
2. Find or type `main` in the "Branch" field
3. Set:
   - **Allowed to push:** No one
   - **Allowed to merge:** Developers + Maintainers
   - **Allowed to force push:** OFF (unchecked)
4. Click **Protect**

### Verify the Protection:
```bash
# Attempt a direct push to main — this should FAIL
echo "# Direct push test" >> README.md
git add README.md
git commit -m "test: attempting direct push (should fail)"
git push origin main

# Expected error:
# remote: GitLab: You are not allowed to push code to protected branches.
# ! [remote rejected] main -> main (pre-receive hook declined)
```

> **If the push succeeds:** Go back to Settings > Repository > Protected branches and verify "Allowed to push" is set to "No one".

---

## Step 4: Create the CODEOWNERS File

The CODEOWNERS file defines who must approve changes to specific files.

### Create the file:
```bash
git checkout develop
```

Create a file named `CODEOWNERS` in the repository root (or `.gitlab/CODEOWNERS`):

```
# Default owner — all files not covered below
*                       @<yourusername>

# Documentation requires tech writer review
/docs/                  @<yourusername>

# CI configuration must be reviewed by platform team
/.gitlab-ci.yml         @<yourusername>
/CODEOWNERS             @<yourusername>

# Infrastructure changes require infrastructure review
/infra/                 @<yourusername>
*.tf                    @<yourusername>
```

> **Replace `@<yourusername>`** with your actual GitLab username. In a real environment, this would be team groups.

### Commit and push:
```bash
git add CODEOWNERS
git commit -m "feat: add CODEOWNERS for file ownership enforcement"
git push origin develop
```

### Enable CODEOWNERS Approval:
1. Go to **Settings > Merge Requests**
2. Scroll to **Merge request approvals**
3. Check **"Require approval from code owners"** (if available — Ultimate feature)

> **Note:** The CODEOWNERS approval requirement is part of the approval rules you'll configure in Step 5.

---

## Step 5: Configure MR Approval Rules

### Required Settings:
Navigate to **Settings > Merge Requests** and configure:

**Approval Rules:**
1. Click **Add approval rule**
2. Configure:
   - **Name:** Peer Review
   - **Number of approvals required:** 2
   - **Eligible approvers:** Add yourself and any other available accounts
3. Click **Save changes**

**Approval Settings (scroll down in Merge request approvals):**
- ✓ **Prevent approval by merge request author** — Author cannot self-approve
- ✓ **Reset approvals when new commits are added** — Prevents approval bypass via late commits
- ✓ **Prevent users from modifying approval rules in merge requests** — Lock the bar
- ✓ **Require user password to approve** (optional — for regulated environments)

### Save all changes.

---

## Step 6: Open a Test Merge Request

Create a simple change on the `develop` branch and open an MR to `main`:

```bash
git checkout develop
echo "# Feature: Hello World" > hello.md
git add hello.md
git commit -m "feat: add hello world feature"
git push origin develop
```

1. Go to **Merge Requests > New merge request**
2. Source branch: `develop`
3. Target branch: `main`
4. Click **Compare branches and continue**
5. Title: `feat: add hello world feature`
6. Submit the MR

### Observe:
- The MR shows "2 approvals required" in the merge widget
- The author cannot approve (if you try, you'll see a message)
- The "Merge" button is greyed out until approval requirements are met

---

## Step 7: Test CODEOWNERS Trigger

Modify a file that has a CODEOWNERS entry:

```bash
echo "# Pipeline update" >> .gitlab-ci.yml
git add .gitlab-ci.yml
git commit -m "test: update pipeline"
git push origin develop
```

Open an MR with this change. Observe that the CODEOWNERS-defined owner is automatically added as a required approver for this MR.

---

## Step 8: Attempt a Push Rule Bypass (Try to Fail)

Try to push directly to `main` again (this should still fail):

```bash
git checkout main
echo "Bypass attempt" >> README.md
git add README.md
git commit -m "chore: bypass attempt"
git push origin main
# Should fail with: remote rejected (pre-receive hook declined)
```

---

## Verification Checklist

Before completing this lab, verify each item:

- [ ] `main` branch shows "Protected" in Settings > Repository > Protected branches
- [ ] "Allowed to push" on main is set to "No one"
- [ ] CODEOWNERS file exists in the repository root
- [ ] MR approval rule "Peer Review" requires 2 approvals
- [ ] "Prevent approval by merge request author" is enabled
- [ ] "Reset approvals when new commits are added" is enabled
- [ ] Direct push to `main` fails with "pre-receive hook declined"
- [ ] Test MR shows correct approval requirements in merge widget

---

## Cleanup

To avoid leaving the lab project cluttered:
1. Leave the MR open (Lab 3 will use this project for compliance setup)
2. Or close/delete the project if it's no longer needed

---

## Solution Reference

See `solution/protected-branch-config.md` for:
- Exact UI settings with screenshots guide
- API equivalents for all configurations
- Terraform configuration to manage these settings as code
