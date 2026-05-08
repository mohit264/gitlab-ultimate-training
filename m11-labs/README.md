# M11 — Hands-On Labs

**Track:** Labs | **Total Duration:** ~9 hours (9 labs × 45–90 minutes) | **Level:** L2–L4 Applied

---

## Overview

The nine labs in this module give you hands-on practice with the most important GitLab Ultimate capabilities, from core DevSecOps to advanced enterprise architecture.

| Lab | Title | Primary Modules | Duration | Difficulty |
|-----|-------|-----------------|----------|------------|
| Lab 1 | Repository Hardening | M06 | 60 min | L2 — Foundational |
| Lab 2 | Full Security Pipeline | M05 | 60 min | L3 — Applied |
| Lab 3 | Compliance Framework | M06 | 60 min | L3 — Applied |
| Lab 4 | GitLab Duo AI-Assisted Development | M07 | 60 min | L2–L3 Applied |
| Lab 5 | SBOM Generation & License Compliance | M05 | 60 min | L3 — Applied |
| Lab 6 | Advanced Pipeline Optimization with DAG | M04 | 60 min | L3–L4 Applied |
| Lab 7 | Git Internals Deep Dive | M08 | 75 min | L4 — Expert |
| Lab 8 | Praefect HA Failover & Failure Mode Diagnosis | M09, M10 | 90 min | L4 — Expert |
| Lab 9 | End-to-End Value Stream Tracing | M01, M06 | 60 min | L3 — Applied |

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

### Lab 4 — GitLab Duo AI-Assisted Development
- [ ] GitLab Duo is enabled at the group level and confirmed active in a project
- [ ] VS Code GitLab Workflow extension is authenticated and Code Suggestions are producing completions
- [ ] You used `/explain` on a vulnerable function and documented at least 2 issues Duo identified
- [ ] You used `/refactor`, applied the trust framework checklist, and committed a modified (not verbatim) version
- [ ] You used `/tests` to generate unit tests and ran them — noting at least 1 test needing manual correction
- [ ] Root Cause Analysis identified the failing job's root cause and your fix made the pipeline green

### Lab 5 — SBOM Generation & License Compliance
- [ ] The pipeline includes `dependency_scanning` and `license_scanning` report artifacts
- [ ] The Security Dashboard shows at least 3 distinct licence types detected
- [ ] You exported the SBOM JSON and can identify the `purl` for at least 5 components
- [ ] A License Compliance policy was created denying GPL-3.0, AGPL-3.0, and LGPL-2.1
- [ ] After pushing the policy, the MR shows a blocking "License Compliance Policy" approval rule
- [ ] The violation was dismissed with a documented exception reason of at least 50 words

### Lab 6 — Advanced Pipeline Optimization with DAG
- [ ] The sequential baseline pipeline runs in GitLab and shows the linear stage progression
- [ ] You calculated the 28-minute sequential duration from the job durations table
- [ ] The optimized DAG pipeline shows `security-scan` running in parallel with the build jobs
- [ ] `build-docker` has two incoming edges in the pipeline graph (from backend AND frontend)
- [ ] The parent-child pipeline split is functional with two trigger jobs in the parent pipeline

### Lab 7 — Git Internals Deep Dive
- [ ] `git cat-file -t` was run on all four object types and returned the correct type for each
- [ ] The Python zlib decode showed `Match: True` for the SHA-1 verification
- [ ] `git verify-pack -v` output shows at least 5 delta objects after `git gc`
- [ ] The object with the deepest delta chain was identified and the file path was found
- [ ] `read-pack-index.py` produced fan-out table output and the object count was verified
- [ ] `pack-analysis.sh` ran `git repack` and reported size before and after

### Lab 8 — Praefect HA Failover Simulation
- [ ] `docker compose up -d` started all 5 services and `docker compose ps` shows all healthy
- [ ] `dial-nodes` showed all 3 Gitaly nodes with `OK` status before any failure simulation
- [ ] After stopping gitaly-2, replication queue entries appeared with `state = 'ready'`
- [ ] After restarting gitaly-2, the replication queue showed 0 pending jobs (catch-up complete)
- [ ] After stopping gitaly-1, Praefect rejected write operations
- [ ] The `dataloss` command output was reviewed and the failover decision was documented
- [ ] After failover, `storage_repositories` shows the new primary with the highest generation

### Lab 9 — End-to-End Value Stream Tracing
- [ ] Issue #N was created with acceptance criteria and assigned to a milestone
- [ ] A branch named `{issue-number}-{description}` was created and linked to the issue
- [ ] At least one commit uses `Fixes #N` in the commit message body
- [ ] The MR automatically shows the linked issue in the "Closes issues" section
- [ ] After merging, issue #N automatically closed with a "closed via merge request" comment
- [ ] The 5-artifact evidence package was assembled with all 5 files non-empty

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
- *[Lab 4 — GitLab Duo AI-Assisted Development](./lab4-gitlab-duo/README.md)*
- *[Lab 5 — SBOM Generation & License Compliance](./lab5-sbom-license-compliance/README.md)*
- *[Lab 6 — Advanced Pipeline Optimization with DAG](./lab6-dag-pipeline-optimization/README.md)*
- *[Lab 7 — Git Internals Deep Dive](./lab7-git-internals-exploration/README.md)*
- *[Lab 8 — Praefect HA Failover Simulation](./lab8-praefect-failover-simulation/README.md)*
- *[Lab 9 — End-to-End Value Stream Tracing](./lab9-value-stream-tracing/README.md)*
