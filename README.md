# GitLab Ultimate DevSecOps Mastery — Training Course Repository

This repository is the companion resource for the **GitLab Ultimate DevSecOps Mastery** instructor-led and self-study training course. It contains module notes, annotated reference examples, hands-on lab guides, and solution files covering all eleven modules across three learning tracks.

---

## Module Index

| Module | Title | Track | Duration | Level |
|--------|-------|-------|----------|-------|
| M01 | Platform Overview & DevSecOps Lifecycle | Foundation | 45 min | L1 — Awareness |
| M02 | GitLab Architecture & Deployment Models | Foundation | 60 min | L2 — Conceptual |
| M03 | Tier Comparison & Licensing | Foundation | 30 min | L2 — Conceptual |
| M04 | CI/CD Pipelines (DAG, Parent-Child, Rules) | Core Platform | 90 min | L3 — Applied |
| M05 | Security Suite (All 7 Scanners) | Core Platform | 90 min | L3 — Applied |
| M06 | Governance, Compliance & Audit | Core Platform | 75 min | L3 — Applied |
| M07 | GitLab Duo (AI Capabilities) | Core Platform | 60 min | L2 — Conceptual |
| M08 | Git Internals & Pack File Mechanics | Advanced Enterprise | 90 min | L4 — Expert |
| M09 | Gitaly Architecture & gRPC | Advanced Enterprise | 90 min | L4 — Expert |
| M10 | Praefect High Availability | Advanced Enterprise | 90 min | L4 — Expert |
| M11 | Hands-On Labs (9 Labs) | Labs | 570 min | L2–L4 Applied |

**Total Duration:** ~21 hours (excluding breaks)

---

## How to Use This Repository

### Mode 1: Self-Study

Work through modules sequentially. Each module `README.md` contains:
- Learning objectives
- Key concepts with explanations
- Text diagrams and reference tables
- Knowledge check questions (attempt before reading answers)

Recommended sequence: M01 → M02 → M03 → M04 → M05 → M06 → M07 → M08 → M09 → M10 → M11

### Mode 2: Instructor-Led Training

The module READMEs are structured to support a slide-free, documentation-driven delivery model.
- Use the README as the running narrative
- Use `examples/` files as live demos (open in VS Code or GitLab Web IDE during class)
- Assign labs from M11 at the end of each track
- Knowledge check questions are suitable for Slido / live polling

Suggested pacing:
- Track 1 (M01–M03): Day 1 Morning
- Track 2 (M04–M07): Day 1 Afternoon + Day 2 Morning
- Track 3 (M08–M10): Day 2 Afternoon
- Labs (M11): Day 2 Late Afternoon or Day 3

### Mode 3: Lab Reference

If you are attending lab sessions only, go directly to `m11-labs/`. Each lab folder contains:
- `README.md` with step-by-step instructions
- A `solution/` subdirectory with the reference implementation

Do not open the `solution/` folder until you have attempted the lab independently.

---

## Prerequisites

### Required Knowledge
- Git fundamentals (clone, branch, merge, rebase)
- Basic YAML syntax
- Docker awareness (pull, run, inspect)
- Basic Linux command-line comfort

### Required Access (for labs)
- GitLab Ultimate SaaS trial account (gitlab.com/users/sign_up) — Ultimate trial is 30 days
- A GitLab group where you have Owner role
- GitLab Runner registered to your group (shared runners on GitLab.com satisfy this)
- Docker Desktop (for local runner use in M08/M09 advanced labs)

### Optional but Recommended
- VS Code with GitLab Workflow extension
- GitLab Duo enabled on your namespace (requires Ultimate trial)

---

## Repository Structure

```
gitlab-ultimate-training/
├── README.md                         # This file
├── .gitignore
│
├── m01-platform-overview/
│   └── README.md                     # DevSecOps lifecycle, toolchain consolidation
│
├── m02-architecture/
│   ├── README.md                     # Deployment models, runner architecture
│   └── examples/
│       └── omnibus-component-map.md  # Component reference table
│
├── m03-tier-comparison/
│   ├── README.md                     # Tier overview, Ultimate exclusives
│   └── examples/
│       └── tier-feature-matrix.md   # 40-feature comparison table
│
├── m04-cicd-pipelines/
│   ├── README.md                     # Pipeline concepts, DAG, rules
│   └── examples/
│       ├── 01-basic-pipeline.yml
│       ├── 02-dag-pipeline.yml
│       ├── 03-parent-pipeline.yml
│       ├── 04-child-pipeline.yml
│       ├── 05-pipeline-with-rules.yml
│       ├── 06-review-apps.yml
│       └── 07-vault-variables.yml
│
├── m05-security-suite/
│   ├── README.md                     # All 7 scanners, vulnerability lifecycle
│   └── examples/
│       ├── 01-full-security-pipeline.yml
│       ├── 02-scan-execution-policy.yml
│       └── 03-mr-approval-policy.yml
│
├── m06-governance-compliance/
│   ├── README.md                     # Compliance frameworks, audit events
│   └── examples/
│       ├── 01-compliance-pipeline.yml
│       ├── 02-CODEOWNERS
│       └── 03-mr-approval-rules.md
│
├── m07-gitlab-duo/
│   ├── README.md                     # Duo Chat, Code Suggestions, AI features
│   └── examples/
│       └── duo-slash-commands-reference.md
│
├── m08-git-internals/
│   ├── README.md                     # Object model, pack files, delta compression
│   └── examples/
│       ├── 01-object-inspection.sh
│       └── 02-repack-strategy.sh
│
├── m09-gitaly-architecture/
│   ├── README.md                     # Why NFS failed, gRPC, @hashed storage
│   └── examples/
│       └── 01-gitaly-config.toml
│
├── m10-praefect-ha/
│   ├── README.md                     # Write path, generation numbers, split-brain
│   └── examples/
│       ├── 01-praefect-config.toml
│       └── 02-prometheus-alerts.yml
│
└── m11-labs/
    ├── README.md                     # Lab overview, environment setup, all 9 checklists
    ├── lab1-repo-hardening/
    │   ├── README.md
    │   ├── CODEOWNERS
    │   └── solution/
    │       └── protected-branch-config.md
    ├── lab2-security-pipeline/
    │   ├── README.md
    │   └── solution/
    │       └── .gitlab-ci.yml
    ├── lab3-compliance-framework/
    │   ├── README.md
    │   └── solution/
    │       ├── compliance-pipeline.yml
    │       └── scan-execution-policy.yml
    ├── lab4-gitlab-duo/
    │   ├── README.md
    │   └── solution/
    │       ├── duo-trust-evaluation-checklist.md
    │       ├── duo-chat-prompts.md
    │       ├── vulnerable-app.py
    │       └── failing-pipeline.yml
    ├── lab5-sbom-license-compliance/
    │   ├── README.md
    │   └── solution/
    │       ├── .gitlab-ci.yml
    │       ├── license-approval-policy.yml
    │       ├── sample-requirements.txt
    │       └── sbom-interpretation-guide.md
    ├── lab6-dag-pipeline-optimization/
    │   ├── README.md
    │   └── solution/
    │       ├── baseline-pipeline.yml
    │       ├── optimized-dag-pipeline.yml
    │       ├── parent-backend-pipeline.yml
    │       └── parent-frontend-pipeline.yml
    ├── lab7-git-internals-exploration/
    │   ├── README.md
    │   └── solution/
    │       ├── inspect-objects.sh
    │       ├── read-pack-index.py
    │       └── pack-analysis.sh
    ├── lab8-praefect-failover-simulation/
    │   ├── README.md
    │   └── solution/
    │       ├── docker-compose.yml
    │       ├── praefect-lab.toml
    │       ├── gitaly-node-1.toml
    │       ├── gitaly-node-2.toml
    │       ├── gitaly-node-3.toml
    │       ├── init-postgres.sql
    │       ├── failover-runbook.md
    │       └── prometheus-queries.md
    └── lab9-value-stream-tracing/
        ├── README.md
        └── solution/
            ├── value-stream-metrics-reference.md
            ├── soc2-evidence-mapping.md
            └── audit-event-export-guide.md
```

---

## Contributing & Corrections

If you find an error in an example file or a knowledge check question, open an issue or MR against this repository. Tag your issue with the module number (e.g., `M04`, `M09`).

---

*Course version: 2.0 | GitLab version target: 17.x | Last updated: 2026-05*
