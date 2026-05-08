# Lab 6 — Advanced Pipeline Optimization with DAG

**Module:** M04 — CI/CD Pipelines (DAG, Parent-Child, Rules)  
**Duration:** 60 minutes  
**Difficulty:** L3–L4 Applied  
**Track:** Core Platform

---

## Learning Objectives

By the end of this lab you will be able to:

1. Profile a sequential pipeline and calculate its total duration from job durations.
2. Draw a dependency graph and identify the critical path.
3. Convert a sequential pipeline to a DAG pipeline using the `needs:` keyword.
4. Measure the theoretical minimum pipeline duration (critical path length).
5. Split a monolithic pipeline into parent and child pipelines for frontend/backend isolation.
6. Use `rules:` to run security scans only on MR pipelines, reducing unnecessary execution.

---

## Prerequisites

- GitLab project with CI/CD enabled
- GitLab Runner with Docker executor (shared runners on GitLab.com work)
- Understanding of basic `.gitlab-ci.yml` structure (stages, jobs, scripts)
- Completed M04 module or equivalent familiarity with GitLab CI/CD concepts

---

## Background: Why DAG Pipelines Matter

A sequential pipeline with 8 jobs, each taking a few minutes, can easily run for 30+ minutes. Many of those jobs are independent — they don't actually need the previous stage to finish before they start. The `needs:` keyword lets you define explicit job-level dependencies, enabling GitLab to run independent jobs in parallel regardless of stage order.

This lab starts with a realistic sequential pipeline and progressively optimizes it.

---

## Step-by-Step Instructions

### Step 1 — Start with the Sequential Baseline Pipeline

1. Copy `solution/baseline-pipeline.yml` to your project as `.gitlab-ci.yml`.
2. Open the file and read through it carefully. Note:
   - It has 6 stages, each waiting for all jobs in the previous stage
   - Each job has a `sleep` command representing realistic build times
   - The total stages: `build → test → security → docker → deploy → integration`
3. Commit and push this file to a branch called `lab6-dag-optimization`:

   ```bash
   git checkout -b lab6-dag-optimization
   cp solution/baseline-pipeline.yml .gitlab-ci.yml
   git add .gitlab-ci.yml
   git commit -m "Add baseline sequential pipeline for DAG optimization lab"
   git push -u origin lab6-dag-optimization
   ```

4. Open the pipeline in GitLab's pipeline visualization. Note the linear progression — each stage waits for the entire previous stage.

---

### Step 2 — Profile the Pipeline: Calculate Total Duration

From the job durations defined in the `baseline-pipeline.yml` scripts, calculate the **total sequential pipeline duration**:

| Job | Stage | Duration (approx.) |
|-----|-------|---------------------|
| `build-backend` | build | 3 min |
| `build-frontend` | build | 3 min |
| `test-unit-backend` | test | 5 min |
| `test-unit-frontend` | test | 5 min |
| `security-scan` | security | 6 min |
| `build-docker` | docker | 4 min |
| `deploy-staging` | deploy | 2 min |
| `integration-test` | integration | 8 min |

**Sequential duration calculation:**

The sequential pipeline runs stages in order. Within each stage, jobs that share a stage run in parallel. Calculate the duration for each stage (the maximum job time within it):

- Stage `build`: max(3, 3) = **3 min** (backend and frontend build in parallel within the stage)
- Stage `test`: max(5, 5) = **5 min**
- Stage `security`: max(6) = **6 min** (only one job)
- Stage `docker`: max(4) = **4 min** (only one job)
- Stage `deploy`: max(2) = **2 min** (only one job)
- Stage `integration`: max(8) = **8 min** (only one job)

**Total: 3 + 5 + 6 + 4 + 2 + 8 = 28 minutes**

Write this number down. You will compare it against the optimized pipeline duration at the end of this lab.

---

### Step 3 — Identify Parallelization Opportunities

Before writing any YAML, analyse the actual dependencies between jobs. A job can run in parallel with another job if it does not need that job's output.

Fill in this dependency matrix (write "Y" if the row job needs the column job's output, "N" if it doesn't):

|  | build-backend | build-frontend | test-unit-backend | test-unit-frontend | security-scan | build-docker | deploy-staging |
|--|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| **test-unit-backend** | Y | N | — | | | | |
| **test-unit-frontend** | N | Y | — | | | | |
| **security-scan** | N | N | N | N | — | | |
| **build-docker** | Y | Y | N | N | N | — | |
| **deploy-staging** | N | N | N | N | N | Y | — |
| **integration-test** | N | N | Y | Y | N | N | Y |

Key insight: `security-scan` depends on neither build job — it can start immediately alongside `build-backend` and `build-frontend` from the very start of the pipeline.

---

### Step 4 — Convert to a DAG Pipeline

Draw the dependency graph first (using the matrix from Step 3), then write the YAML.

**Dependency graph:**

```
START
  ├── build-backend ──────────────────────────────┐
  │       └── test-unit-backend ──────────────────┤
  │                                                ├── build-docker ── deploy-staging
  ├── build-frontend ─────────────────────────────┤         │
  │       └── test-unit-frontend ─────────────────┘         │
  │                                                          │
  └── security-scan (independent, runs immediately)         │
                                                             ▼
                                      integration-test (needs: deploy-staging +
                                                              test-unit-backend +
                                                              test-unit-frontend)
```

1. Remove the `stages:` key (or keep it — stages are optional when using `needs:` throughout).
2. Add a `needs:` list to each job specifying only the jobs it directly depends on.
3. The `security-scan` job has **no `needs:` key** — it runs immediately when the pipeline starts, in parallel with the build jobs.

Copy `solution/optimized-dag-pipeline.yml` to your project as `.gitlab-ci.yml` or write it yourself using the dependency graph above.

---

### Step 5 — Verify Artifacts Flow Correctly

In a real pipeline, jobs pass build artifacts to downstream jobs. The `needs:` keyword with `artifacts: true` ensures the artifact from a needed job is downloaded before the dependent job starts.

Verify in your optimized pipeline:

1. `test-unit-backend` has `needs: [{job: build-backend, artifacts: true}]` — it downloads the compiled backend binary.
2. `build-docker` has `needs: [{job: build-backend, artifacts: true}, {job: build-frontend, artifacts: true}]` — it needs both build outputs to assemble the Docker image.
3. `integration-test` has `needs: [{job: deploy-staging, artifacts: false}, ...]` — it only needs to know deploy-staging succeeded, not download its artifacts.

After pushing the optimized pipeline, look at the pipeline graph visualization. It should show the DAG structure with `security-scan` running in the first "column" alongside the build jobs.

---

### Step 6 — Measure the Theoretical Minimum Duration

The critical path is the longest chain of dependent jobs. No amount of parallelism can shorten this path.

**Critical path analysis:**

- Path 1: `build-backend (3) → test-unit-backend (5) → build-docker (4) → deploy-staging (2) → integration-test (8)` = **22 min**
- Path 2: `build-frontend (3) → test-unit-frontend (5) → build-docker (4) → deploy-staging (2) → integration-test (8)` = **22 min**
- Path 3: `security-scan (6) → [nothing]` = **6 min** (parallel, does not extend critical path)

**Critical path:** 22 minutes (either path 1 or path 2; they are equal length)  
**Sequential duration:** 28 minutes  
**Time saved:** 6 minutes (21% reduction)

Note: `security-scan` runs in 6 minutes in parallel with the first 6 minutes of the critical path, so it adds zero time to the total pipeline duration.

---

### Step 7 — Add a Parent-Child Pipeline Split

For large monorepos, splitting frontend and backend into separate child pipelines reduces cognitive complexity and allows teams to own their own pipeline configurations.

1. Review `solution/parent-backend-pipeline.yml` and `solution/parent-frontend-pipeline.yml`.
2. Create a `ci/` directory in your project and copy both files there.
3. Modify your main `.gitlab-ci.yml` to use the parent-child trigger pattern:

   ```yaml
   # Parent pipeline — triggers child pipelines in parallel
   stages:
     - trigger

   trigger-backend:
     stage: trigger
     trigger:
       include: ci/parent-backend-pipeline.yml
       strategy: depend   # Parent pipeline waits for child; child failure fails parent
     rules:
       - changes:
           - backend/**/*
           - ci/parent-backend-pipeline.yml

   trigger-frontend:
     stage: trigger
     trigger:
       include: ci/parent-frontend-pipeline.yml
       strategy: depend
     rules:
       - changes:
           - frontend/**/*
           - ci/parent-frontend-pipeline.yml
   ```

4. Push the change. In the pipeline visualization, you should see the parent pipeline with two trigger jobs, each expanding to show the child pipeline's jobs.

---

### Step 8 — Implement Security Scans Only on MR Pipelines

Running the security scanner on every push to every branch wastes runner minutes. Use `rules:` to run it only when it matters.

1. In your optimized pipeline, modify the `security-scan` job:

   ```yaml
   security-scan:
     stage: security
     image: python:3.11-slim
     # No 'needs' — can start immediately, parallel to builds
     script:
       - echo "Running security scan (simulated)..."
       - sleep 6
     rules:
       # Run on MR pipelines
       - if: $CI_PIPELINE_SOURCE == "merge_request_event"
       # Run on the default branch (catches merged code)
       - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH
       # Skip on all other branch pushes (developer feedback branches, etc.)
       - when: never
   ```

2. Push to your `lab6-dag-optimization` branch directly (not via MR). Verify the pipeline runs WITHOUT the `security-scan` job.
3. Open an MR for the branch. Verify the pipeline now INCLUDES the `security-scan` job.

This pattern is a common optimization in real GitLab installations — it can reduce runner usage significantly in active repositories.

---

### Step 9 — Verification Checklist

- [ ] The `baseline-pipeline.yml` is committed and runs in GitLab — you can see the linear stage progression in the pipeline visualization
- [ ] You calculated the sequential duration (28 min) from the job durations and verified it against your reasoning
- [ ] The optimized DAG pipeline is committed — the pipeline graph shows `security-scan` running in parallel with the build jobs
- [ ] `build-docker` starts only after both `build-backend` and `build-frontend` complete (verify via the pipeline graph that it has two incoming edges)
- [ ] The parent-child pipeline split is functional — two trigger jobs appear in the parent pipeline, each expanding to show a child pipeline

---

## Further Reading

- [GitLab DAG pipelines documentation](https://docs.gitlab.com/ee/ci/directed_acyclic_graph/)
- [Parent-child pipelines](https://docs.gitlab.com/ee/ci/pipelines/parent_child_pipelines.html)
- [Pipeline rules reference](https://docs.gitlab.com/ee/ci/yaml/index.html#rules)
- [Pipeline efficiency tips](https://docs.gitlab.com/ee/ci/pipelines/pipeline_efficiency.html)
