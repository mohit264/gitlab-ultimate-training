# GitLab Tier Feature Matrix

This matrix covers 40 key capabilities across Free, Premium, and Ultimate. Features marked with a bullet in a tier column are available in that tier and all higher tiers (each tier is additive).

Legend: `✓` = Available | `—` = Not available | `(partial)` = Limited version available

---

## CI/CD

| # | Feature | Free | Premium | Ultimate | Notes |
|---|---------|------|---------|---------|-------|
| 1 | Basic CI/CD pipelines (`.gitlab-ci.yml`) | ✓ | ✓ | ✓ | Core feature |
| 2 | Shared runners (GitLab.com) | ✓ | ✓ | ✓ | Free: 400 CI min/mo; Premium: 10,000; Ultimate: 50,000 |
| 3 | Environments and deployments | ✓ | ✓ | ✓ | |
| 4 | Artifacts and caching | ✓ | ✓ | ✓ | |
| 5 | Multi-project pipelines | — | ✓ | ✓ | Trigger pipelines in other projects |
| 6 | Parent-child pipelines | — | ✓ | ✓ | Dynamic child pipeline generation |
| 7 | DAG pipelines (`needs:`) | ✓ | ✓ | ✓ | |
| 8 | Merge Trains | — | ✓ | ✓ | Queue MRs for serial merging |
| 9 | Pipeline subscriptions | — | ✓ | ✓ | Subscribe to upstream pipeline results |
| 10 | Review Apps | ✓ | ✓ | ✓ | Dynamic environments per MR |

---

## Security (Scanners & Policies)

| # | Feature | Free | Premium | Ultimate | Notes |
|---|---------|------|---------|---------|-------|
| 11 | SAST (Static Application Security Testing) | (partial) | — | ✓ | Free: limited ruleset; Ultimate: full 50+ language coverage |
| 12 | DAST (Dynamic Application Security Testing) | — | — | ✓ | Active probing of running application |
| 13 | Dependency Scanning (SCA) | — | — | ✓ | Third-party library CVE detection |
| 14 | Container Scanning | — | — | ✓ | Docker image OS package scanning |
| 15 | Secret Detection | (partial) | — | ✓ | Free: current branch; Ultimate: historical + advanced rules |
| 16 | License Compliance | — | — | ✓ | Open-source license policy enforcement |
| 17 | SBOM Generation (CycloneDX) | — | — | ✓ | Software Bill of Materials export |
| 18 | Security Dashboard (group/instance) | — | — | ✓ | Portfolio-level vulnerability view |
| 19 | Vulnerability Management (lifecycle) | — | — | ✓ | Persistent vuln records with state machine |
| 20 | Scan Execution Policies | — | — | ✓ | Policy-enforced scans, cannot be bypassed |
| 21 | MR Approval Policies (security-based) | — | — | ✓ | Block merge on critical vulns |
| 22 | Dependency Firewall | — | — | ✓ | Block malicious packages at pull time |

---

## Compliance & Governance

| # | Feature | Free | Premium | Ultimate | Notes |
|---|---------|------|---------|---------|-------|
| 23 | Protected branches | ✓ | ✓ | ✓ | Restrict push/force-push |
| 24 | CODEOWNERS | ✓ | ✓ | ✓ | Require owner approval for changed files |
| 25 | Required MR approvals | — | ✓ | ✓ | Minimum approver count |
| 26 | MR approval rules (advanced) | — | — | ✓ | Separation of duties, eligibility rules |
| 27 | Compliance Frameworks | — | — | ✓ | Group-level mandatory pipeline assignment |
| 28 | Compliance Pipelines | — | — | ✓ | Mandatory scans project maintainers cannot override |
| 29 | Audit Events (standard) | ✓ | ✓ | ✓ | Basic event log |
| 30 | Audit Events (advanced / streaming) | — | — | ✓ | Extended events, streaming to SIEM |
| 31 | External Status Checks | — | — | ✓ | Require external system approval before merge |
| 32 | Separation of Duties (Author ≠ Approver) | — | ✓ | ✓ | Premium adds basic; Ultimate adds policy control |

---

## AI (GitLab Duo)

| # | Feature | Free | Premium | Ultimate | Notes |
|---|---------|------|---------|---------|-------|
| 33 | Code Suggestions | — | ✓ (Duo Pro) | ✓ (Duo Pro/Ent) | Add-on purchase required on Premium; included in some Ultimate plans |
| 34 | Duo Chat (general) | — | ✓ (Duo Pro) | ✓ (Duo Pro/Ent) | |
| 35 | MR Summary (AI-generated) | — | ✓ (Duo Pro) | ✓ (Duo Pro/Ent) | |
| 36 | Root Cause Analysis (CI failure) | — | ✓ (Duo Pro) | ✓ (Duo Pro/Ent) | |
| 37 | Explain Vulnerability | — | — | ✓ (Duo Ent) | Requires Ultimate + Duo Enterprise |
| 38 | Vulnerability Resolution (AI fix) | — | — | ✓ (Duo Ent) | |
| 39 | Self-hosted AI Gateway | — | — | ✓ (Duo Ent) | Data stays on-premises |
| 40 | Org-context customisation | — | — | ✓ (Duo Ent) | Fine-tune on internal codebase |

---

## Quick Reference: Typical Upgrade Triggers

### Free → Premium
- Need multi-project or parent-child pipelines
- Need required MR approvals
- Need Merge Trains
- Team size growing beyond hobby/small-team use

### Premium → Ultimate
- Security team needs portfolio-level vulnerability management
- Compliance requirements (SOC 2, PCI DSS, ISO 27001)
- Need Scan Execution Policies (enforce scans via policy, not project CI)
- Need Compliance Frameworks / Compliance Pipelines
- Need License Compliance or SBOM generation
- Need DAST, full Container Scanning, or full Dependency Scanning
- Need advanced Audit Event streaming to SIEM

### Adding Duo Enterprise
- Developers need AI-assisted vulnerability remediation
- Security team needs AI-powered triage in Security Dashboard
- Data residency requirements need self-hosted AI gateway

---

*Note: Pricing and feature availability are subject to change. Always verify current features and pricing at [about.gitlab.com/pricing](https://about.gitlab.com/pricing/) and the [feature comparison page](https://about.gitlab.com/pricing/feature-comparison/).*
