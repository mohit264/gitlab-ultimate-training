# M11 — Hands-On Labs

**Track:** Labs | **Total Duration:** ~3 hours (60 + 60 + 60 minutes) | **Level:** L3–L4 Applied

---

## Overview

The three labs in this module give you hands-on practice with the most important GitLab Ultimate capabilities:

| Lab | Title | Duration | Focus |
|-----|-------|----------|-------|
| Lab 1 | Repository Hardening | 60 min | Branch protection, CODEOWNERS, MR approval rules |
| Lab 2 | Full Security Pipeline | 60 min | All 7 scanners, vulnerability triage, MR approval policy |
| Lab 3 | Compliance Framework | 60 min | Compliance Framework, Compliance Pipeline, Audit Events, SOC 2 evidence |

---

## Environment Setup

### Required Access

Before starting the labs, confirm you have:

1. **GitLab Ultimate Trial account**
   - Sign up at: https://gitlab.com/users/sign_up
   - Start a 30-day Ultimate trial: Admin > Subscription > Start free trial
   - If using a company GitLab instance: confirm your namespace has Ultimate features enabled

2. **A GitLab Group where you are Owner**
   - Create one at: Groups > New Group
   - Name it something memorable: `devsecops-training-<yourname>`
   - Set visibility to **Private**

3. **GitLab Runner**
   - For GitLab.com: Shared runners are available automatically (no setup required)
   - For self-managed: Register a runner with Docker executor:
     ```bash
     # Install runner
     curl -L "https://packages.gitlab.com/install/repositories/runner/gitlab-runner/script.deb.sh" | sudo bash
     sudo apt-get install gitlab-runner
     
     # Register with your instance
     sudo gitlab-runner register \
       --url "https://gitlab.com" \
       --registration-token "YOUR_GROUP_RUNNER_TOKEN" \
       --executor docker \
       --docker-image alpine:3.19 \
       --description "Training Lab Runner"
     ```

4. **Docker** (for advanced labs and local testing)
   - Install Docker Desktop: https://docs.docker.com/get-docker/

5. **Git** (local)
   - Any recent version (2.35+)
   - Configured: `git config --global user.email "you@example.com"`

---

## Lab Success Criteria

### Lab 1 — Repository Hardening
- [ ] Main branch is protected with no direct push allowed
- [ ] A CODEOWNERS file enforces ownership rules
- [ ] MR approval rules require 2 approvals, no self-approval, reset on new commits
- [ ] Attempting a direct push to main returns a rejection error

### Lab 2 — Security Pipeline
- [ ] All 7 security scanners are running in the pipeline
- [ ] The Security Dashboard shows findings from your pipeline
- [ ] You have triaged at least one vulnerability (confirmed, dismissed with reason, or created an issue)
- [ ] An MR Approval Policy blocks a merge with a Critical finding
- [ ] You introduced a deliberate vulnerability and verified the policy blocked the MR

### Lab 3 — Compliance Framework
- [ ] A Compliance Framework exists at the group level
- [ ] The Compliance Framework is applied to a project
- [ ] The Compliance Pipeline runs mandatory scans (verified by checking pipeline details)
- [ ] A project maintainer cannot override the compliance scans (test by modifying .gitlab-ci.yml)
- [ ] Audit events were generated and exported
- [ ] You assembled the components of an SOC 2 evidence package

---

## General Lab Tips

1. **Work in a dedicated group**: All labs should be done in the group you created above. This keeps your training work separate from production projects.

2. **Use the Web IDE**: For editing files without a local git setup, use GitLab's Web IDE (Edit > Web IDE in any repository).

3. **Check the Audit Log early**: After completing each action in the lab, check the Audit Log (Group > Security & Compliance > Audit Events) to see the event recorded. This builds familiarity with the audit trail before Lab 3.

4. **Don't look at solution files until stuck**: The solution files in each lab's `solution/` subdirectory are reference implementations. Attempt the lab independently first.

5. **Save time by using API**: Many settings that take multiple UI clicks can be configured with a single API call. The solution guides show API equivalents.

---

*Labs:*
- *[Lab 1 — Repository Hardening](./lab1-repo-hardening/README.md)*
- *[Lab 2 — Full Security Pipeline](./lab2-security-pipeline/README.md)*
- *[Lab 3 — Compliance Framework](./lab3-compliance-framework/README.md)*
