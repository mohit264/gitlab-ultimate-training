# Lab 3 — Compliance Framework

**Duration:** 60 minutes | **Level:** L3-L4 — Applied | **Prerequisite:** M06, Labs 1 & 2

---

## Objective

Configure a group-level Compliance Framework with a mandatory Compliance Pipeline, verify that project maintainers cannot bypass mandatory security scans, generate compliance evidence events, and package the evidence for an SOC 2 audit review.

---

## Step 1: Create the Compliance Pipeline Project

The Compliance Pipeline lives in a **dedicated project** that is separate from the projects it governs. Project maintainers should NOT have write access to this project.

1. In your training group, create a new project:
   - **Name:** `compliance-pipeline-config`
   - **Visibility:** Private
   - **Role:** You are Owner of this project (but project maintainers of governed projects will only have Reporter or no access)

2. Create `.gitlab-ci.yml` in the compliance pipeline project using the content from `solution/compliance-pipeline.yml`.

> **Alternative:** Create a new file directly in the GitLab Web IDE and copy the content from `solution/compliance-pipeline.yml`.

---

## Step 2: Create the Compliance Framework

1. Navigate to your group (not a project — the **group** level)
2. Go to **Security & Compliance > Compliance Framework** (may be under "Settings" depending on your GitLab version)
3. Click **Add framework**
4. Configure:
   - **Name:** `SOC2-Production`
   - **Description:** `Mandatory compliance controls for SOC 2 Type II - CC6.8, CC7.1, CC6.1`
   - **Color:** Red (for high-importance visual indicator)
   - **Pipeline configuration:** `compliance/.gitlab-ci.yml@<yourgroup>/compliance-pipeline-config`
     > Replace `<yourgroup>` with your actual group path

5. Click **Save changes**

---

## Step 3: Apply the Framework to a Project

Apply the Compliance Framework to the project you hardened in Lab 1 (`hardened-app`), or to the `vulnerable-webapp` from Lab 2:

1. Go to the **project** (not the group)
2. **Settings > General > Compliance framework**
3. Select **SOC2-Production** from the dropdown
4. Click **Save changes**

---

## Step 4: Trigger a Pipeline and Verify Compliance Pipeline Runs

Make a change to the governed project to trigger a pipeline:

```bash
cd hardened-app  # or vulnerable-webapp
git checkout main
echo "# Compliance test" >> README.md
git add README.md
git commit -m "chore: trigger compliance pipeline test"
git push origin main
```

Wait for the pipeline to complete, then:

1. Go to **CI/CD > Pipelines** in the `hardened-app` project
2. You should see TWO pipelines for the same commit:
   - The **project pipeline** (from the project's own `.gitlab-ci.yml`)
   - The **compliance pipeline** (from the compliance framework)
3. Click on the compliance pipeline — verify it has the mandatory scan jobs

---

## Step 5: Verify the Compliance Pipeline Cannot Be Overridden

This is the key compliance property — project maintainers cannot remove mandatory scans.

### Attempted Override (Should Fail to Remove Scans):

As a project maintainer (Maintainer role, not Owner), try to:
1. Remove all security scan jobs from the project's `.gitlab-ci.yml`
2. Push the change

```bash
# Replace .gitlab-ci.yml content with a minimal pipeline
cat > .gitlab-ci.yml << 'EOF'
stages:
  - build

build:
  stage: build
  script:
    - echo "Build only, no security scans"
EOF

git add .gitlab-ci.yml
git commit -m "chore: remove security scans (should still run via compliance pipeline)"
git push origin main
```

### Expected Result:
After the push, go to **CI/CD > Pipelines**. You will see:
- The project pipeline: runs only the `build` job (maintainer's pipeline)
- The compliance pipeline: **still runs SAST, Secret Detection, License Scanning** (mandatory scans cannot be removed)

This demonstrates separation of duties — the compliance team controls mandatory scans independently.

---

## Step 6: Generate Audit Events

Perform the following actions to generate audit log entries:

### A. Add a user to the group and then remove them:
1. Go to your group > **Members**
2. **Invite members** — add any email address
3. Go back to Members and remove the user you just added

### B. Merge an MR (with required approvals):
1. Create a feature branch in `hardened-app`
2. Open an MR to `main`
3. Get the required approvals (in a training environment, you may need to temporarily lower the approval count or use multiple accounts)
4. Merge the MR

### C. Apply and remove the compliance framework:
1. Go to `hardened-app` settings
2. Remove the `SOC2-Production` compliance framework
3. Re-apply it

### D. Modify a branch protection rule:
1. Go to `hardened-app` Settings > Repository > Protected branches
2. Temporarily allow Maintainers to push to main
3. Revert the change

---

## Step 7: Export the Audit Event Log

1. Go to your group > **Security & Compliance > Audit Events**
2. Filter by:
   - Date range: today
   - Event type: All (or filter for specific events)
3. Click **Export as CSV** (download the audit log)

Review the CSV and identify entries for:
- User additions/removals (Access Control — CC6.2)
- MR merge events (Change Management — CC8.1)
- Compliance framework changes (CC2.1)
- Branch protection changes (CC6.6)

---

## Step 8: Package the SOC 2 Evidence

For an SOC 2 Type II audit, package the following evidence:

### Evidence Structure:
Create a local directory `soc2-evidence-lab3/` with:

```
soc2-evidence-lab3/
├── compliance-framework/
│   ├── framework-definition.md          # Screenshot or description of SOC2-Production framework
│   ├── compliance-pipeline.yml          # The mandatory pipeline YAML (versioned)
│   └── projects-with-framework.txt      # List of projects with SOC2-Production applied
│
├── change-management/
│   ├── audit-events-export.csv          # Audit log export from GitLab
│   ├── branch-protection-settings.md    # Screenshot of main branch protection config
│   └── mr-approval-settings.md          # Screenshot of MR approval rule configuration
│
└── security-scanning/
    ├── scan-execution-policy.yml         # Policy definition (from Lab 2)
    └── pipeline-evidence.txt             # URLs of pipelines with compliance scans
```

### Collect the Evidence:

```bash
# Create the evidence directory
mkdir -p soc2-evidence-lab3/{compliance-framework,change-management,security-scanning}

# Document the compliance framework
cat > soc2-evidence-lab3/compliance-framework/framework-definition.md << 'EOF'
# Compliance Framework: SOC2-Production

Applied to: hardened-app, vulnerable-webapp
Pipeline configuration: compliance/.gitlab-ci.yml@<yourgroup>/compliance-pipeline-config
Purpose: Enforce mandatory security scans for SOC 2 Type II CC6.8, CC7.1

Mandatory scans enforced:
- SAST (Security/SAST.gitlab-ci.yml)
- Secret Detection (Jobs/Secret-Detection.gitlab-ci.yml)
- License Scanning (Security/License-Scanning.gitlab-ci.yml)

Projects cannot override these scans. Verified by: <your-name>, <date>
EOF

# Copy the audit events CSV (downloaded in Step 7)
# cp ~/Downloads/audit_events_*.csv soc2-evidence-lab3/change-management/audit-events-export.csv

# Copy the compliance pipeline YAML
cp solution/compliance-pipeline.yml soc2-evidence-lab3/security-scanning/

echo "Evidence package structure created."
ls -la soc2-evidence-lab3/
```

---

## Verification Checklist

- [ ] `compliance-pipeline-config` project exists with compliance pipeline YAML
- [ ] `SOC2-Production` compliance framework exists at group level with pipeline configuration
- [ ] At least one project (`hardened-app` or `vulnerable-webapp`) has `SOC2-Production` applied
- [ ] After removing security scans from the project's CI, the compliance pipeline still ran mandatory scans
- [ ] Audit events were generated (visible in Security & Compliance > Audit Events)
- [ ] Audit event CSV was exported
- [ ] Evidence package directory structure was created
- [ ] You can identify at least 3 different audit event types in the CSV

---

## Advanced Challenge (Optional)

If you finish early, try this additional exercise:

**Configure Audit Event Streaming** to send events to a webhook (simulating a SIEM integration):

1. Go to your group > **Security & Compliance > Audit Event Streaming**
2. Click **Add streaming destination**
3. Use a free webhook testing service (e.g., webhook.site) as the destination URL
4. Generate some audit events (make changes in your project)
5. Check the webhook receiver — you should see the events arriving as JSON

This simulates how audit events would flow to Splunk, Sumo Logic, or another SIEM in a production environment.

---

## Solution Reference

See `solution/compliance-pipeline.yml` and `solution/scan-execution-policy.yml` for the complete implementation.
