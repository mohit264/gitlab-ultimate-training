# M03 — Tier Comparison & Licensing

**Track:** Foundation | **Duration:** 30 min | **Level:** L2 — Conceptual

---

## Learning Objectives

By the end of this module you will be able to:

1. Identify which features are exclusive to GitLab Ultimate vs Premium vs Free.
2. Explain the security features that require Ultimate and why they are tier-restricted.
3. Differentiate GitLab Duo Pro from Duo Enterprise in terms of features and use cases.
4. Describe the licensing model (per-seat, per-month, annual) and how seat counting works.
5. Make a justified tier recommendation for a given organisation profile.

---

## 1. Tier Overview

GitLab is sold in three tiers:

```
┌────────────────────────────────────────────────────────────────────────────┐
│                           GitLab Tier Hierarchy                             │
│                                                                             │
│   FREE              PREMIUM             ULTIMATE                           │
│   ──────            ───────             ────────                           │
│   Open source       Professional        Enterprise security,               │
│   core features     DevOps              compliance & AI                    │
│                                                                             │
│   $0/user/month     ~$29/user/month     ~$99/user/month                    │
│   (GitLab.com)      (GitLab.com)        (GitLab.com)                       │
│                                                                             │
│   Self-Managed:     Self-Managed:       Self-Managed:                      │
│   CE (Community     EE (Enterprise      EE with Ultimate                   │
│   Edition)          Edition) w/         license                            │
│                     Premium license                                        │
└────────────────────────────────────────────────────────────────────────────┘
```

Each tier is **additive** — Ultimate includes everything in Premium, which includes everything in Free.

---

## 2. Ultimate-Exclusive Security Features

The following security capabilities are available **only** on Ultimate. This is the most common justification for Ultimate upgrade:

| Security Feature | What It Does | Why It Matters |
|-----------------|-------------|----------------|
| **SAST** (full) | Static Application Security Testing — analyses source code for vulnerabilities without executing it. Covers 50+ languages. | Finds injection flaws, auth issues, etc. in code before they reach production. |
| **DAST** | Dynamic Application Security Testing — actively probes a running application for vulnerabilities (OWASP Top 10). | Catches vulnerabilities that only appear at runtime (e.g., misconfigured headers, auth bypass in deployed app). |
| **Dependency Scanning** | Analyses third-party libraries and packages for known CVEs using the GitLab Advisory Database. | Most modern apps are >80% third-party code by volume. |
| **Container Scanning** | Scans Docker image layers for OS package vulnerabilities (uses Trivy or Grype). | Container base images accumulate CVEs; scanning catches these before deployment. |
| **Secret Detection** | Scans commit history and current code for accidentally committed secrets (API keys, tokens, passwords). | Secrets in source code are a top-3 cause of breaches. Free tier has a limited version; Ultimate adds historical scanning and advanced rule sets. |
| **License Compliance** | Identifies open-source licenses in your dependencies and enforces license policies (e.g., block GPL in proprietary code). | Critical for legal risk management in commercial software. |
| **SBOM Generation** | Generates a Software Bill of Materials (CycloneDX format) for every build. | Required by US Federal EO 14028 and increasingly by enterprise procurement requirements. |
| **Security Dashboard** | Group/instance-level aggregated view of all vulnerabilities across all projects. | Enables security team to manage risk at portfolio level, not project-by-project. |
| **Vulnerability Management** | Full vulnerability lifecycle: detected → confirmed → dismissed → resolved. Persistent across pipeline runs. | Without this, vulnerabilities are just log entries. With it, they are managed work items with owners and SLAs. |
| **Scan Execution Policies** | YAML-defined policies that force specific scans to run on all pipelines in a group, regardless of project `.gitlab-ci.yml`. | Compliance requirement: security team can ensure scans run even if developers remove them from CI. |
| **MR Approval Policies** | Block MR merges based on vulnerability severity, license violations, or SBOM requirements. | Automates the security gate — no manual security review needed for low-risk changes. |
| **Compliance Frameworks** | Group-level mandatory pipeline configuration that cannot be overridden by project maintainers. | SOC 2, PCI DSS, ISO 27001 compliance often requires this separation of duties. |
| **Audit Events (Advanced)** | Extended audit trail covering policy changes, security finding state changes, compliance framework assignments. | Required for SOC 2 Type II evidence packages. |

---

## 3. GitLab Duo: Pro vs Enterprise

GitLab Duo is the AI-powered developer assistant suite. It is sold as an add-on to both Premium and Ultimate.

```
┌──────────────────────────────────────────────────────────────────────────┐
│                         GitLab Duo Feature Comparison                     │
├────────────────────────────────┬───────────────┬──────────────────────────┤
│ Feature                        │ Duo Pro       │ Duo Enterprise            │
├────────────────────────────────┼───────────────┼──────────────────────────┤
│ Code Suggestions               │ ✓             │ ✓                        │
│ (IDE integration)              │               │                          │
├────────────────────────────────┼───────────────┼──────────────────────────┤
│ Duo Chat (general Q&A)         │ ✓             │ ✓                        │
├────────────────────────────────┼───────────────┼──────────────────────────┤
│ Explain Code                   │ ✓             │ ✓                        │
├────────────────────────────────┼───────────────┼──────────────────────────┤
│ Generate Tests                 │ ✓             │ ✓                        │
├────────────────────────────────┼───────────────┼──────────────────────────┤
│ Refactor Code                  │ ✓             │ ✓                        │
├────────────────────────────────┼───────────────┼──────────────────────────┤
│ Fix Code                       │ ✓             │ ✓                        │
├────────────────────────────────┼───────────────┼──────────────────────────┤
│ MR Summary                     │ ✓             │ ✓                        │
│ (auto-generated description)   │               │                          │
├────────────────────────────────┼───────────────┼──────────────────────────┤
│ Explain Vulnerability          │ ✗             │ ✓ (Ultimate only)        │
├────────────────────────────────┼───────────────┼──────────────────────────┤
│ Root Cause Analysis            │ ✗             │ ✓                        │
│ (CI job failure analysis)      │               │                          │
├────────────────────────────────┼───────────────┼──────────────────────────┤
│ Vulnerability Resolution        │ ✗             │ ✓ (Ultimate only)        │
│ (AI-suggested fix for vuln)    │               │                          │
├────────────────────────────────┼───────────────┼──────────────────────────┤
│ Duo Chat in Security Dashboard │ ✗             │ ✓ (Ultimate only)        │
├────────────────────────────────┼───────────────┼──────────────────────────┤
│ GitLab Duo for GitOps          │ ✗             │ ✓                        │
├────────────────────────────────┼───────────────┼──────────────────────────┤
│ Self-hosted AI gateway         │ ✗             │ ✓                        │
│ (data stays on-prem)           │               │                          │
├────────────────────────────────┼───────────────┼──────────────────────────┤
│ Customise with org context     │ ✗             │ ✓ (bring your own repos) │
└────────────────────────────────┴───────────────┴──────────────────────────┘

Add-on pricing (approximate):
  Duo Pro:        ~$19/user/month  (works with Premium or Ultimate)
  Duo Enterprise: ~$39/user/month  (requires Ultimate)
```

**Key decision point:** If an organisation needs AI-assisted vulnerability explanation and remediation — where Duo reads a SAST finding and suggests a code fix — they need Duo Enterprise on top of Ultimate. This is the primary upsell from Duo Pro.

---

## 4. Licensing Model

### Seat Counting
GitLab licenses are **per unique user per month**, billed annually. A "seat" is consumed by any user who:
- Has access to a paid-tier group or project
- Has logged in at any point during the billing period

Bots, service accounts, and deprovisioned users **do not** consume seats (if properly deactivated).

### True-Up Model
GitLab uses a **true-up** model for Self-Managed. At the annual renewal, the customer pays for any seats used above the purchased quantity during the year. This means:
- You cannot be locked out for exceeding your seat count mid-year
- You will owe the pro-rated cost for overage seats at renewal

### GitLab.com vs Self-Managed Licensing
| Aspect | GitLab.com | Self-Managed |
|--------|-----------|--------------|
| Licensing | Per-namespace (group) | Per-instance |
| Billing | Monthly or annual | Annual |
| Seat enforcement | Hard limit (upgrade prompt) | True-up at renewal |
| Trial duration | 30 days Ultimate trial | 30 days Ultimate trial |

---

## 5. Tier Recommendation Framework

Use this framework when advising an organisation on tier selection:

**Choose Free if:**
- Open-source project with community contributors
- Individual developer or very small team (<5) with no compliance needs
- Evaluation/proof of concept only

**Choose Premium if:**
- Organisation needs multi-project pipelines, parent-child pipelines
- Needs required merge approvals and protected branches (beyond Free limits)
- Needs Merge Trains for busy main branches
- Has 50–500 developers and standard DevOps practices

**Choose Ultimate if:**
- Organisation has a security team that needs portfolio-level vulnerability management
- Subject to compliance frameworks (SOC 2, PCI DSS, ISO 27001, FedRAMP)
- Needs to enforce security scanning via policy (not rely on project-level goodwill)
- Needs Compliance Pipelines for separation of duties
- Has audit requirements (Advanced Audit Events)
- Needs License Compliance for legal risk management
- Has 500+ developers where automation of security gates provides ROI

---

## Knowledge Check Questions

**Q1 (L2):** A company is currently on GitLab Premium. Their security team complains that they cannot see a consolidated view of vulnerabilities across all 200 projects in their organisation. Which specific GitLab feature do they need, and which tier provides it?

> **Answer:** They need the **Security Dashboard** (group-level vulnerability aggregation) and **Vulnerability Management** (persistent vulnerability lifecycle tracking), both of which require **GitLab Ultimate**. Premium does not include either feature.

**Q2 (L2):** What is the difference between a Scan Execution Policy and including a security scan directly in a project's `.gitlab-ci.yml`, and why would an organisation prefer the policy approach?

> **Answer:** A Scan Execution Policy is defined in a separate security policy project at the group level and is enforced by GitLab regardless of what a project's `.gitlab-ci.yml` contains. A project maintainer can remove security scan jobs from their `.gitlab-ci.yml`, but cannot remove a policy-enforced scan. This provides **separation of duties** — the security team owns and enforces scan policy; developers own their pipelines. This is also a requirement for compliance frameworks like SOC 2 that mandate security controls cannot be bypassed by individual developers.

**Q3 (L3):** A financial services organisation requires: (a) SAST and dependency scanning on every MR, (b) automated blocking of MRs with Critical vulnerabilities, (c) a full audit trail exportable for SOC 2 review, and (d) AI-assisted vulnerability remediation suggestions for developers. List the minimum required GitLab tier and add-on, and identify which feature satisfies each requirement.

> **Answer:** Minimum: **Ultimate** tier + **Duo Enterprise** add-on. (a) SAST and Dependency Scanning — Ultimate-only scanners, enforced via Scan Execution Policy. (b) MR Approval Policy with vulnerability severity threshold — Ultimate feature. (c) Advanced Audit Events — Ultimate feature. (d) Vulnerability Resolution (AI-suggested code fix) — Duo Enterprise feature on Ultimate.

**Q4 (L2):** How does GitLab's true-up licensing model for Self-Managed deployments differ from a hard seat cap, and what is the operational implication for a platform administrator?

> **Answer:** With a hard seat cap, exceeding the purchased seat count would either lock out new users or require an immediate license upgrade. With true-up, GitLab allows overage seats throughout the year and reconciles the cost at annual renewal. The operational implication: administrators are not forced into emergency license purchases when headcount grows, but they must track seat utilisation (via Admin > Subscription) and budget for the true-up payment at renewal. Unmonitored seat growth can result in a surprise invoice at renewal.

**Q5 (L3):** An organisation wants to implement GitLab Duo for their 300-person engineering team. 280 developers do general coding work; 20 are on the security team and need AI-assisted vulnerability triage and remediation. What is the most cost-effective Duo licensing strategy?

> **Answer:** License 20 seats of **Duo Enterprise** (for the security team who need Explain Vulnerability, Vulnerability Resolution, and Security Dashboard integration) and 280 seats of **Duo Pro** (for the general developers who need Code Suggestions and Duo Chat). This is more cost-effective than purchasing Duo Enterprise for all 300 users, since Duo Enterprise is approximately 2x the price of Duo Pro per seat and the security-specific features are only needed by the 20 security team members.

---

*See also: [tier-feature-matrix.md](./examples/tier-feature-matrix.md)*

*Next module: [M04 — CI/CD Pipelines](../m04-cicd-pipelines/README.md)*
