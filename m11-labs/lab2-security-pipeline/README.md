# Lab 2 — Full Security Pipeline

**Duration:** 60 minutes | **Level:** L3 — Applied | **Prerequisite:** M04, M05

---

## Objective

Set up a complete DevSecOps pipeline with all GitLab security scanners, triage a vulnerability through the full lifecycle, and configure a policy that blocks MRs introducing Critical vulnerabilities.

---

## Step 1: Create a Project with Sample Vulnerable Code

Create a new project in your training group with some intentionally vulnerable code for scanning.

### Create the project:
1. Go to your training group
2. **New Project > Create blank project**
3. Name: `vulnerable-webapp`
4. Visibility: **Private**
5. Initialize with README: ✓

### Add a sample Python application:

Create a file `app.py` with the following content (this has deliberate vulnerabilities for scanning purposes):

```python
# app.py — Sample Flask application (intentionally vulnerable for lab purposes)
import sqlite3
import subprocess
from flask import Flask, request, jsonify

app = Flask(__name__)

# Vulnerability 1: SQL Injection — string concatenation instead of parameterised query
@app.route('/user')
def get_user():
    username = request.args.get('username', '')
    conn = sqlite3.connect('users.db')
    # VULNERABLE: directly concatenating user input
    query = "SELECT * FROM users WHERE username = '" + username + "'"
    cursor = conn.execute(query)
    return jsonify(cursor.fetchall())

# Vulnerability 2: Command Injection
@app.route('/ping')
def ping():
    host = request.args.get('host', 'localhost')
    # VULNERABLE: passing user input to shell command
    output = subprocess.check_output('ping -c 1 ' + host, shell=True)
    return output.decode()

# Vulnerability 3: Hardcoded secret (for Secret Detection lab)
API_SECRET_KEY = "sk-abc123def456ghi789jkl012mno345pqr678"
DATABASE_PASSWORD = "SuperSecret123!"

if __name__ == '__main__':
    app.run(debug=True)  # debug=True in production is also a vulnerability
```

Create a `requirements.txt`:
```
flask==2.1.0
requests==2.27.1
```

> **Note:** These versions are intentionally outdated to trigger Dependency Scanning findings.

Commit and push these files to the `main` branch.

---

## Step 2: Add the Security Pipeline

Create `.gitlab-ci.yml` in the repository root with the full security pipeline.

See `solution/.gitlab-ci.yml` for the complete implementation, or build it yourself:

```yaml
stages:
  - test
  - security

include:
  - template: Security/SAST.gitlab-ci.yml
  - template: Security/Dependency-Scanning.gitlab-ci.yml
  - template: Jobs/Secret-Detection.gitlab-ci.yml
  - template: Security/License-Scanning.gitlab-ci.yml
```

> For DAST and Container Scanning, you would need a running application or a Docker image to scan. For this lab, focus on SAST, Dependency Scanning, and Secret Detection.

Commit `.gitlab-ci.yml` to trigger the first pipeline.

---

## Step 3: Enable All Scanners

Verify the pipeline is running by going to **CI/CD > Pipelines**. You should see:
- A pipeline is running (triggered by your commit)
- The pipeline contains jobs from the security templates (e.g., `semgrep-sast`, `gemnasium-python-dependency_scanning`, `secret_detection`)

Wait for the pipeline to complete.

---

## Step 4: Review the Security Dashboard

After the pipeline completes:

1. Go to **Security & Compliance > Security Dashboard**
   - Observe the vulnerability trend chart (shows new findings)
   - Observe the vulnerability count by severity

2. Go to **Security & Compliance > Vulnerability Report**
   - You should see:
     - SAST findings: SQL Injection, Command Injection (from `app.py`)
     - Secret Detection finding: the hardcoded API key and database password
     - Dependency Scanning findings: CVEs in the outdated Flask and requests versions

---

## Step 5: Triage Vulnerabilities

Practice the vulnerability lifecycle with three different triage actions:

### Action A: Confirm a vulnerability (create an issue)

1. Find the SQL Injection finding in the Vulnerability Report
2. Click on it to open the vulnerability details
3. Click **Create issue**
4. The vulnerability is now linked to a GitLab issue with automatic description
5. The vulnerability status changes to "Confirmed"

### Action B: Dismiss a finding as acceptable risk

1. Find the Command Injection finding
2. Click **Dismiss vulnerability**
3. Select reason: **"Used in tests only"** (or another appropriate reason)
4. Add a comment explaining why this is acceptable
5. Click **Dismiss**
6. The finding moves to "Dismissed" state in the Vulnerability Report

### Action C: Dismiss a false positive

1. Find any finding that seems like a false positive
2. Click **Dismiss vulnerability**
3. Select reason: **"False positive"**
4. Add a comment explaining the false positive assessment
5. Click **Dismiss**

---

## Step 6: Configure an MR Approval Policy

Create a Security Policy that blocks merges introducing Critical vulnerabilities.

1. Go to **Security & Compliance > Policies**
2. Click **New policy**
3. Select **Merge Request Approval Policy**
4. Configure in the YAML editor:

```yaml
---
approval_policy:
  - name: Block on Critical Vulnerabilities
    enabled: true
    rules:
      - type: scan_finding
        branches:
          - main
        scanners:
          - sast
          - secret_detection
          - dependency_scanning
        vulnerabilities_allowed: 0
        severity_levels:
          - critical
        vulnerability_states:
          - new_needs_triage
          - detected
    approvals_required: 1
    approval_settings:
      block_branch_modification: true
```

5. Click **Create policy**

---

## Step 7: Introduce a Deliberate Critical Vulnerability

Create a feature branch and introduce a new, clear SQL injection:

```bash
git checkout -b feature/new-endpoint
```

Add to `app.py`:
```python
# NEW: Another SQL injection endpoint (for lab verification)
@app.route('/product')
def get_product():
    product_id = request.args.get('id', '')
    conn = sqlite3.connect('products.db')
    query = f"SELECT * FROM products WHERE id = {product_id}"  # SQL Injection
    cursor = conn.execute(query)
    return jsonify(cursor.fetchall())
```

```bash
git add app.py
git commit -m "feat: add product endpoint"
git push -u origin feature/new-endpoint
```

Open an MR from `feature/new-endpoint` → `main`.

---

## Step 8: Verify the Policy Blocks the MR

After the pipeline completes on the MR:

1. Go to the MR
2. In the merge widget, you should see a message like:
   ```
   This merge request cannot be merged.
   Security policies require approval from: [security-approver]
   Reason: 1 critical security finding detected.
   ```
3. The **Merge** button is blocked

**This is the intended result.** The policy is working.

To observe what happens when the policy is satisfied:
1. Go to **Security & Compliance > Vulnerability Report**
2. Find the Critical finding introduced in the MR
3. Dismiss it with reason "Used in tests only"
4. Return to the MR — the policy block should be lifted

---

## Verification Checklist

- [ ] Security pipeline runs successfully with at least 3 scanner types
- [ ] SAST findings appear in the Vulnerability Report (SQL Injection, Command Injection)
- [ ] Secret Detection found at least one hardcoded secret
- [ ] At least one vulnerability was confirmed (linked to an issue)
- [ ] At least one vulnerability was dismissed with a reason
- [ ] An MR Approval Policy was created and linked to the project
- [ ] A test MR with a Critical finding shows the merge block message
- [ ] The MR becomes mergeable after the finding is dismissed

---

## Cleanup

1. Close or delete the `feature/new-endpoint` MR
2. The `vulnerable-webapp` project can be deleted or kept for Lab 3

---

## Solution Reference

See `solution/.gitlab-ci.yml` for the complete security pipeline implementation with all scanners configured.
