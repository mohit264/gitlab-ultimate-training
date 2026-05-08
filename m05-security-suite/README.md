# M05 — Security Suite: All 7 Scanners, Vulnerability Lifecycle & Policies

**Track:** Core Platform | **Duration:** 90 min | **Level:** L3 — Applied

---

## Learning Objectives

By the end of this module you will be able to:

1. Name all 7 GitLab security scanners and describe what each scans.
2. Explain the vulnerability lifecycle: detected → confirmed → dismissed → resolved.
3. Configure a full security pipeline using GitLab-managed templates via `include:`.
4. Describe the difference between the Security Dashboard and the Vulnerability Report.
5. Write a Scan Execution Policy to enforce security scans across a group.
6. Write an MR Approval Policy to block merges based on vulnerability severity.
7. Explain SBOM generation and when it is legally required.

---

## 1. The 7 Security Scanners

GitLab Ultimate includes seven distinct security scanning capabilities. Each scanner operates at a different layer of the software stack.

```
┌──────────────────────────────────────────────────────────────────────────┐
│                    GitLab Security Scanner Coverage                       │
│                                                                          │
│  CODE          ┌──────────────────────────────────────────────────────┐  │
│                │  1. SAST — Static Application Security Testing        │  │
│                │     Analyses SOURCE CODE without executing it.        │  │
│                │     Languages: Go, Python, Java, JS, Ruby, PHP, C/C++│  │
│                │     Finds: Injection, XSS, SSRF, hardcoded secrets   │  │
│                └──────────────────────────────────────────────────────┘  │
│                                                                          │
│                ┌──────────────────────────────────────────────────────┐  │
│                │  7. Secret Detection                                  │  │
│                │     Scans commits and file content for secrets        │  │
│                │     (API keys, tokens, passwords, private keys)       │  │
│                │     Includes historical commit scanning (Ultimate)    │  │
│                └──────────────────────────────────────────────────────┘  │
│                                                                          │
│  DEPENDENCIES  ┌──────────────────────────────────────────────────────┐  │
│                │  2. Dependency Scanning (SCA)                         │  │
│                │     Analyses package manifests for CVEs               │  │
│                │     Sources: NVD, GitLab Advisory Database, OSV       │  │
│                │     Formats: npm, pip, gem, maven, gradle, cargo      │  │
│                └──────────────────────────────────────────────────────┘  │
│                                                                          │
│                ┌──────────────────────────────────────────────────────┐  │
│                │  6. License Compliance                                │  │
│                │     Identifies open-source licenses in dependencies   │  │
│                │     Can block: GPL, AGPL, LGPL if policy says so      │  │
│                └──────────────────────────────────────────────────────┘  │
│                                                                          │
│  CONTAINER     ┌──────────────────────────────────────────────────────┐  │
│                │  4. Container Scanning                                │  │
│                │     Scans Docker IMAGE LAYERS for OS CVEs             │  │
│                │     Backend: Trivy or Grype                           │  │
│                │     Finds CVEs in: Ubuntu/Debian/Alpine base packages │  │
│                └──────────────────────────────────────────────────────┘  │
│                                                                          │
│  RUNTIME       ┌──────────────────────────────────────────────────────┐  │
│                │  3. DAST — Dynamic Application Security Testing       │  │
│                │     Actively PROBES a running application             │  │
│                │     Mimics: OWASP ZAP (GitLab uses ZAP internally)    │  │
│                │     Finds: misconfigs, auth bypass, injection at RT   │  │
│                └──────────────────────────────────────────────────────┘  │
│                                                                          │
│  INVENTORY     ┌──────────────────────────────────────────────────────┐  │
│                │  5. SBOM (Software Bill of Materials)                 │  │
│                │     Generates CycloneDX JSON of all components        │  │
│                │     Required: US EO 14028, EU Cyber Resilience Act    │  │
│                └──────────────────────────────────────────────────────┘  │
└──────────────────────────────────────────────────────────────────────────┘
```

### Scanner Summary Table

| # | Scanner | Runs On | What It Finds | Template Path |
|---|---------|---------|---------------|---------------|
| 1 | SAST | Source code | Code vulnerabilities (injection, auth) | `Security/SAST.gitlab-ci.yml` |
| 2 | Dependency Scanning | Package manifests | CVEs in third-party libraries | `Security/Dependency-Scanning.gitlab-ci.yml` |
| 3 | DAST | Running application | Runtime vulnerabilities (OWASP Top 10) | `DAST.gitlab-ci.yml` |
| 4 | Container Scanning | Docker image | OS package CVEs in containers | `Security/Container-Scanning.gitlab-ci.yml` |
| 5 | SBOM | Source + dependencies | Software inventory (not a scanner per se) | `Security/Dependency-Scanning.gitlab-ci.yml` |
| 6 | License Compliance | Package manifests | License type and policy violations | `Security/License-Scanning.gitlab-ci.yml` |
| 7 | Secret Detection | Git history + files | Committed secrets (API keys, tokens) | `Jobs/Secret-Detection.gitlab-ci.yml` |

---

## 2. Vulnerability Lifecycle

GitLab stores security findings as persistent database records — not just pipeline log entries. Each finding has a **state** that represents its lifecycle:

```
Pipeline runs → Scanner finds vulnerability
                         │
                         ▼
              ┌─────────────────────┐
              │    DETECTED         │  New finding, not yet reviewed
              │    (default state)  │
              └──────────┬──────────┘
                         │
               ┌─────────┴─────────┐
               │                   │
               ▼                   ▼
    ┌──────────────────┐  ┌──────────────────┐
    │   CONFIRMED      │  │   DISMISSED      │
    │                  │  │                  │
    │ Real issue,      │  │ Not applicable,  │
    │ create Issue     │  │ false positive,  │
    │ or MR to fix     │  │ accepted risk    │
    └────────┬─────────┘  └──────────────────┘
             │              ↑ Requires reason:
             │              │  - False positive
             │              │  - Acceptable risk
             │              │  - Used in tests only
             ▼              │  - Not applicable
    ┌──────────────────┐    │
    │   RESOLVED       │    │ Auto-dismissed
    │                  │    │ when finding
    │ Fix merged,      │    │ disappears from
    │ finding no longer│    │ scanner output
    │ appears in scan  │    │
    └──────────────────┘
```

### Key Points about Persistence

- Findings persist across pipeline runs. Fixing a vulnerability marks it as Resolved — it doesn't disappear.
- A dismissed finding requires a human to select a dismissal reason — this creates an audit trail.
- If a dismissed finding reappears in a later scan (regression), it returns to Detected state.
- The Security Dashboard shows findings aggregated across ALL projects in a group — not per-pipeline.

---

## 3. Including Security Templates

GitLab provides managed CI/CD templates for each scanner. Using `include: template:` is the recommended approach:

```yaml
include:
  - template: Security/SAST.gitlab-ci.yml
  - template: Security/Dependency-Scanning.gitlab-ci.yml
  - template: Security/Container-Scanning.gitlab-ci.yml
  - template: Jobs/Secret-Detection.gitlab-ci.yml
  - template: Security/License-Scanning.gitlab-ci.yml
  - template: DAST.gitlab-ci.yml
```

Templates are maintained by GitLab and updated with each release. They inject jobs into the `test` stage by default. You can override variables to configure scanner behaviour.

---

## 4. Security Dashboard vs Vulnerability Report

These are two distinct views — understanding the difference is important:

| Feature | Security Dashboard | Vulnerability Report |
|---------|------------------|---------------------|
| Scope | Group or instance (aggregated) | Project or group |
| View | Trend charts (vulns over time) | Flat list of findings |
| State filter | Active (Detected + Confirmed) | All states |
| Primary use | Security team portfolio overview | Developer triage |
| Links | Links to project-level reports | Links to individual vuln details |

---

## 5. Security Policies

GitLab Ultimate provides two types of security policies, defined as YAML in a dedicated **Security Policy Project** linked to a group or project:

### Scan Execution Policies
Force specific scans to run on all pipelines in the scope, regardless of what the project `.gitlab-ci.yml` contains. Even if a developer removes SAST from their pipeline, the policy enforces it.

### MR Approval Policies
Block MR merges when security conditions are met — e.g., block if the MR introduces a Critical severity vulnerability that is not dismissed.

See `examples/02-scan-execution-policy.yml` and `examples/03-mr-approval-policy.yml` for YAML definitions.

---

## 6. SBOM (Software Bill of Materials)

An SBOM is a machine-readable inventory of all software components (libraries, packages, OS layers) included in an application.

### Why It Matters
- **US Federal:** Executive Order 14028 (2021) requires SBOM for software sold to US federal government.
- **EU:** Cyber Resilience Act requires SBOM for CE-marked products.
- **Enterprise Procurement:** Large enterprises are increasingly requiring SBOMs from software vendors.
- **Vulnerability Response:** When a new critical CVE is announced (e.g., Log4Shell), you can scan your SBOMs to identify which of your products are affected in minutes rather than days.

### GitLab Output
GitLab generates SBOMs in **CycloneDX JSON** format as a pipeline artifact. The SBOM is linked to the pipeline and the deployment, providing provenance.

---

## Knowledge Check Questions

**Q1 (L3):** A developer dismisses a SAST finding as "False Positive" without adding an explanation in the dismissal comment. The security team wants to audit all dismissals. Where is this information recorded, and what mechanism prevents developers from dismissing vulnerabilities silently?

> **Answer:** Every vulnerability state change (including dismissals) is recorded in the GitLab Audit Event log with the user, timestamp, old state, new state, and dismissal reason. To prevent silent dismissals, administrators can configure a **Security Policy (MR Approval Policy)** that requires security team approval for any MR that dismisses a vulnerability. Additionally, the Vulnerability Report shows all dismissed findings with their dismissal reason, so the security team can review the dismissal rationale.

**Q2 (L3):** Explain the architectural reason why DAST requires a different pipeline stage setup than SAST, and what must be true about the pipeline topology for DAST to work.

> **Answer:** SAST operates on static source code — it runs during the `test` stage with no additional infrastructure. DAST operates on a **running application** — it must actively probe HTTP endpoints. This means DAST requires: (1) The application to be built and deployed to an accessible URL before DAST runs — this means DAST must run in a stage **after** a deploy stage (typically a review app or staging deployment). (2) The `DAST_WEBSITE` variable (or `environment: url:`) must be set so the DAST scanner knows where to probe. (3) If using DAST in a CI pipeline without a deployed app, you can use `dast-runner` with a locally started application, but this requires more complex pipeline configuration.

**Q3 (L2):** A team includes Secret Detection in their `.gitlab-ci.yml`. A new engineer joins and doesn't realise this, removes the Secret Detection job, and pushes a commit with a hardcoded API key. How would GitLab Scan Execution Policies have prevented this from being undetected?

> **Answer:** A **Scan Execution Policy** at the group level would have enforced Secret Detection on all pipelines in the group, regardless of what the project `.gitlab-ci.yml` contains. The engineer's pipeline would still include a Secret Detection job injected by the policy — even with the project-level job removed. The policy-injected scanner would have detected the hardcoded API key and reported the finding to the Security Dashboard. The MR Approval Policy could then be configured to block the MR until the finding is reviewed.

**Q4 (L3):** What is the difference between Dependency Scanning and Container Scanning, and in what scenario would you have a high-severity finding in one but not the other for the same application?

> **Answer:** **Dependency Scanning** analyses application-level package manifests (package.json, requirements.txt, pom.xml) for CVEs in third-party libraries your code explicitly depends on. **Container Scanning** scans the Docker image's OS package layers (e.g., Debian apt packages in the base image) for CVEs. A scenario: an app uses `requests==2.28.0` (no known CVEs) — Dependency Scanning finds nothing. But the Docker image uses `python:3.11-buster` as base, and the Debian buster base has a critical `openssl` CVE — Container Scanning finds it, Dependency Scanning does not. Conversely, if the app depends on `log4j 2.14.0` (Log4Shell CVE), Dependency Scanning finds it, but Container Scanning may not (since Log4Shell is a Java library, not an OS package).

**Q5 (L3):** An organisation wants to implement a "zero Critical vulnerabilities in production" policy. Describe the complete GitLab configuration required: which policy type, which settings, and what exception process exists for emergency deployments.

> **Answer:** Required configuration: (1) **MR Approval Policy** in the Security Policy Project: set `approval_settings.block_unresolved_discussions: false`, define a rule `if: security_findings.severity contains "critical" and security_findings.state not in ["dismissed"]` requiring approval from the `security-team` group. (2) The policy blocks any MR that introduces a Critical finding until either: the finding is remediated (vulnerability removed from code), or a security team member approves the MR (and thereby accepts the risk). Exception process: for emergency deployments, a security team member with `Approver` role can approve the MR with an accepted-risk dismissal reason — this generates an Audit Event with the approver's identity, timestamp, and justification, satisfying compliance requirements while allowing the emergency deploy.

---

*See also: [01-full-security-pipeline.yml](./examples/01-full-security-pipeline.yml)*

*Next module: [M06 — Governance & Compliance](../m06-governance-compliance/README.md)*
