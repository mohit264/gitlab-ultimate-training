# M04 — CI/CD Pipelines: DAG, Parent-Child, Rules, and Advanced Patterns

**Track:** Core Platform | **Duration:** 90 min | **Level:** L3 — Applied

---

## Learning Objectives

By the end of this module you will be able to:

1. Describe the anatomy of a `.gitlab-ci.yml` pipeline: stages, jobs, scripts, artifacts, cache.
2. Explain DAG (Directed Acyclic Graph) execution and implement a pipeline using `needs:` to minimise pipeline duration.
3. Design a parent-child pipeline pattern for a monorepo, including dynamic child pipeline generation.
4. Write `rules:` conditions using `if:`, `changes:`, and `when:` to control job execution across branches, MRs, and schedules.
5. Configure a Review App deployment with dynamic environment URL.
6. Integrate HashiCorp Vault secrets into a pipeline using the `secrets:` keyword.

---

## 1. Pipeline Anatomy

A GitLab CI pipeline is defined in `.gitlab-ci.yml` at the root of a repository. The key structural elements:

```
.gitlab-ci.yml
│
├── Global keywords
│   ├── stages:          # Define stage order
│   ├── default:         # Default settings for all jobs
│   ├── variables:       # Pipeline-level variables
│   ├── include:         # Import other YAML files/templates
│   └── workflow:        # Control when the pipeline runs
│
└── Job definitions
    ├── job-name:
    │   ├── stage:       # Which stage this job belongs to
    │   ├── image:       # Docker image to use
    │   ├── script:      # Commands to run
    │   ├── before_script / after_script
    │   ├── artifacts:   # Files to preserve after job
    │   ├── cache:       # Files to cache between jobs
    │   ├── rules:       # When this job should run
    │   ├── needs:       # DAG dependency declarations
    │   ├── environment: # Deployment environment
    │   └── variables:   # Job-level variables
    └── ...
```

### Execution Flow

By default, GitLab executes jobs **in parallel within a stage** and stages **sequentially**. All jobs in stage N must complete before any job in stage N+1 begins. If any job fails, subsequent stages are skipped (unless `allow_failure: true`).

```
Stage: build    ──────────────────────────────▶ parallel
                 [build-backend]  [build-frontend]  [build-docs]
                        ✓               ✓                ✓
Stage: test     ──────────────────────────────▶ parallel
                 [unit-tests]   [lint]   [integration-tests]
                        ✓         ✓              ✓
Stage: deploy   ──────────────────────────────▶ parallel
                 [deploy-staging]
                        ✓
```

**Problem:** In the flow above, `unit-tests` must wait for ALL of build-backend, build-frontend, and build-docs to complete, even if `unit-tests` only depends on `build-backend`. DAG solves this.

---

## 2. DAG Pipelines (Directed Acyclic Graph)

DAG execution uses the `needs:` keyword to declare explicit job dependencies, bypassing stage ordering. A job with `needs:` runs as soon as all its listed dependencies complete — regardless of whether other jobs in the same stage are still running.

### Visual Comparison

```
Sequential (default):          DAG (with needs:):
─────────────────────          ─────────────────────────────────
build-backend   (30s)          build-backend (30s)──▶unit-tests (20s)
build-frontend  (60s)          build-frontend(60s)──▶e2e-tests  (40s)
      ↓ (wait for both)                  ↑ no waiting between
unit-tests      (20s)          Both test jobs start as soon as
e2e-tests       (40s)          their specific build dep completes

Total sequential: 150s         Total DAG: max(30+20, 60+40) = 100s
                               33% faster in this scenario
```

See `examples/02-dag-pipeline.yml` for a working implementation.

---

## 3. Parent-Child Pipelines

Parent-child pipelines allow a single pipeline to spawn sub-pipelines dynamically. This is the recommended pattern for **monorepos** where different components have different CI requirements.

### Use Cases
- Monorepo with backend and frontend codebases — each has its own pipeline logic
- Generated pipelines — compute the list of changed services at runtime and generate a pipeline dynamically
- Large pipelines — split a massive `.gitlab-ci.yml` into maintainable components

### Key Keywords
- `trigger: include:` — Trigger a child pipeline from a YAML file in the repo
- `trigger: strategy: depend` — Parent waits for child to complete (and reflects child status)
- `needs: pipeline:` — Reference artifacts from a child pipeline in the parent

See `examples/03-parent-pipeline.yml` and `examples/04-child-pipeline.yml`.

---

## 4. Pipeline Rules

The `rules:` keyword is the modern replacement for `only:` / `except:`. Rules are evaluated top-to-bottom; the first matching rule determines the job's state.

### Rule Clauses

| Clause | Type | Description |
|--------|------|-------------|
| `if:` | Condition | Evaluate a CI variable expression |
| `changes:` | Condition | Check if specific files changed |
| `exists:` | Condition | Check if files exist in the repo |
| `when:` | Action | `on_success`, `always`, `never`, `manual`, `delayed` |
| `allow_failure:` | Action | Whether job failure blocks the pipeline |
| `variables:` | Action | Set variables if this rule matches |

### Common Rule Patterns

```yaml
# Run on main branch only
rules:
  - if: $CI_COMMIT_BRANCH == "main"

# Run on MRs only
rules:
  - if: $CI_PIPELINE_SOURCE == "merge_request_event"

# Run on schedule only
rules:
  - if: $CI_PIPELINE_SOURCE == "schedule"

# Run when specific files change (MRs only)
rules:
  - if: $CI_PIPELINE_SOURCE == "merge_request_event"
    changes:
      - backend/**/*
      - requirements.txt

# Manual job except on main
rules:
  - if: $CI_COMMIT_BRANCH == "main"
    when: on_success
  - when: manual
```

See `examples/05-pipeline-with-rules.yml` for a comprehensive example.

---

## 5. Review Apps

Review Apps create a temporary, live deployment of your application for every merge request. This allows reviewers to test the actual running application rather than just reading code.

### Pattern
```
Feature branch push
       ↓
CI Pipeline runs
       ↓
review-deploy job: deploys to dynamic URL  ←── environment: name: review/$CI_COMMIT_REF_SLUG
       ↓                                        url: https://$CI_COMMIT_REF_SLUG.review.example.com
MR gets "View App" button linked to URL
       ↓
MR merged → review-stop job cleans up environment
```

Key configuration:
- `environment: name: review/$CI_COMMIT_REF_SLUG` — dynamic environment name per branch
- `environment: url: https://$CI_COMMIT_REF_SLUG.review.example.com` — dynamic URL
- `environment: on_stop: review-stop` — reference the cleanup job
- `environment: action: stop` on the stop job

See `examples/06-review-apps.yml`.

---

## 6. HashiCorp Vault Integration

GitLab CI can retrieve secrets from HashiCorp Vault using JWT authentication. The runner authenticates with Vault using a short-lived JWT token issued by GitLab, Vault validates it against GitLab's JWKS endpoint, and returns the requested secrets.

### How it Works
1. Runner requests a JWT from GitLab for the job
2. Runner presents the JWT to Vault's `auth/jwt/login` endpoint
3. Vault validates the JWT signature against GitLab's public keys
4. Vault returns a Vault token with the configured policy
5. Runner uses the Vault token to fetch the specified secrets
6. Secrets are injected as files or environment variables into the job

The `secrets:` keyword in `.gitlab-ci.yml` automates steps 1–5. See `examples/07-vault-variables.yml`.

---

## Example Files in This Module

| File | Demonstrates |
|------|-------------|
| [`01-basic-pipeline.yml`](./examples/01-basic-pipeline.yml) | Stages, jobs, artifacts, cache — foundational patterns |
| [`02-dag-pipeline.yml`](./examples/02-dag-pipeline.yml) | `needs:` keyword, parallel execution, duration optimisation |
| [`03-parent-pipeline.yml`](./examples/03-parent-pipeline.yml) | `trigger:` keyword, monorepo splitting |
| [`04-child-pipeline.yml`](./examples/04-child-pipeline.yml) | Child pipeline structure, artifacts to parent |
| [`05-pipeline-with-rules.yml`](./examples/05-pipeline-with-rules.yml) | `rules:` with `if:`, `changes:`, `when:` |
| [`06-review-apps.yml`](./examples/06-review-apps.yml) | Dynamic environments, `on_stop`, ephemeral review apps |
| [`07-vault-variables.yml`](./examples/07-vault-variables.yml) | `secrets:` keyword, JWT Vault auth |

---

## Knowledge Check Questions

**Q1 (L3):** A pipeline has three build jobs (build-api: 4min, build-ui: 8min, build-docs: 2min) and three test jobs (test-api: 3min, test-ui: 5min, test-docs: 1min), where each test job only depends on its corresponding build job. With default stage ordering (no `needs:`), what is the total minimum pipeline duration? With DAG using `needs:`, what is the minimum pipeline duration? Show your reasoning.

> **Answer:** Default stages: build stage = max(4, 8, 2) = 8 min. Test stage = max(3, 5, 1) = 5 min. Total = 13 min. With DAG: test-api can start 4min after start (build-api completes), finishes at 7min. test-ui starts at 8min, finishes at 13min. test-docs starts at 2min, finishes at 3min. Critical path = max(4+3, 8+5, 2+1) = max(7, 13, 3) = 13min. No improvement in this case because test-ui depends on the longest build. However, if test-api needs to be chained to something else (e.g., integration tests), DAG would allow test-api's downstream to start at 7min instead of waiting for test-ui to also finish.

**Q2 (L3):** What is the difference between `only: changes:` and `rules: changes:`, and why does the `rules:` approach produce more predictable behaviour on protected branches?

> **Answer:** With `only: changes:`, the behaviour on a new branch or when there is no previous pipeline to diff against is undefined — GitLab may run the job or skip it unpredictably. With `rules: - changes:` the `changes:` clause always requires an `if:` clause to anchor it to a pipeline source (typically `$CI_PIPELINE_SOURCE == "merge_request_event"`). This is important because `changes:` is evaluated as a diff against the target branch for MR pipelines. On protected branches (push pipelines), there may be no meaningful diff context, so pairing `changes:` with an MR-only `if:` ensures the job only runs in the context where the diff is well-defined. Without the anchor, the job may run unexpectedly on every push to main.

**Q3 (L2):** In a parent-child pipeline, a developer adds `strategy: depend` to the trigger job. What does this change, and what are the tradeoffs?

> **Answer:** Without `strategy: depend`, the parent pipeline considers the trigger job successful as soon as the child pipeline is started (fire-and-forget). The parent pipeline can complete while the child is still running. With `strategy: depend`, the trigger job in the parent waits for the child pipeline to complete and reflects the child's final status (pass/fail). Tradeoff: `strategy: depend` gives accurate overall status (parent fails if child fails) and allows the parent to wait before proceeding to downstream jobs that need the child's artifacts — but it increases parent pipeline duration. Use it when downstream jobs in the parent depend on the child's outcome. Omit it when the child pipeline is truly independent and its status doesn't block the parent's delivery flow.

**Q4 (L3):** A `rules: changes:` block is defined as: `changes: [backend/**, requirements.txt]`. A developer pushes a commit that modifies only `README.md`. Will the job run? Now assume this is a scheduled pipeline — will the job run? Explain the behaviour difference.

> **Answer:** For a push pipeline on a feature branch: the diff shows only `README.md` changed, so `changes:` evaluates to false, and the job is skipped. For a scheduled pipeline: `changes:` always evaluates to **true** on scheduled pipelines because there is no diff context (no "what changed since last push"). GitLab conservatively runs jobs with `changes:` on schedules to ensure they always run when explicitly triggered by schedule. This is intentional — scheduled pipelines are typically used for nightly builds or security scans where you want comprehensive coverage regardless of file changes.

**Q5 (L3):** Describe the security mechanism by which a GitLab CI pipeline authenticates to HashiCorp Vault without storing a long-lived Vault token in the CI configuration. What prevents a pipeline from a different project from using the same JWT to access your Vault secrets?

> **Answer:** GitLab issues a short-lived JWT (JSON Web Token) for each CI job, signed with GitLab's private key. The JWT contains job-specific claims: `project_id`, `project_path`, `namespace_id`, `ref`, `pipeline_source`, etc. The JWT is valid for the duration of the job only. In Vault, the JWT auth method is configured with a **bound claims** policy — e.g., `bound_claims.project_id = "42"`. Vault validates the JWT signature against GitLab's JWKS endpoint, then checks that the JWT's claims match the bound claims. A JWT from a different project will have a different `project_id` claim, and Vault's bound claims check will reject it. A long-lived Vault token is never stored in GitLab — only the transient job JWT is used, and it expires with the job.

---

*Next module: [M05 — Security Suite](../m05-security-suite/README.md)*
