# M07 — GitLab Duo: AI-Powered Developer Capabilities

**Track:** Core Platform | **Duration:** 60 min | **Level:** L2 — Conceptual

---

## Learning Objectives

By the end of this module you will be able to:

1. Describe the GitLab Duo feature set across both Duo Pro and Duo Enterprise tiers.
2. Explain how Code Suggestions works technically (context window, IDE integration, model).
3. Use Duo Chat slash commands effectively for common developer tasks.
4. Describe Explain Vulnerability and Vulnerability Resolution and their impact on MTTM (Mean Time to Mitigate).
5. Explain GitLab Duo's privacy posture — what data leaves your environment and under what conditions.
6. Differentiate when to use Duo Pro vs Duo Enterprise based on team needs.

---

## 1. Duo Chat

Duo Chat is GitLab's conversational AI interface, accessible from:
- The GitLab web UI (side panel, `?` icon)
- VS Code and JetBrains IDEs via the GitLab Workflow extension
- The GitLab CLI (`glab duo ask`)

Duo Chat is context-aware — when opened from a specific view (a file, an MR, a vulnerability), it automatically has context about that item and you can ask questions without re-explaining the context.

### Context Sources

| Where You Open Duo Chat | Available Context |
|------------------------|-------------------|
| Repository file viewer | Current file content, recent blame, related files |
| Merge Request | MR title, description, diff, pipeline status, linked issues |
| Issue | Issue title, description, comments, linked MRs |
| Pipeline Job | Job log output, pipeline YAML definition |
| Vulnerability (Enterprise) | Vulnerability details, affected code, CVE description, SBOM |
| CI/CD Editor | Current pipeline YAML, GitLab CI documentation |

---

## 2. Code Suggestions

Code Suggestions provides inline AI code completion as you type, similar to GitHub Copilot. It works in:
- VS Code (via GitLab Workflow extension)
- JetBrains IDEs (IntelliJ, PyCharm, GoLand, etc.)
- Neovim
- GitLab Web IDE

### Technical Architecture

```
Developer Types Code
       │
       ▼
IDE Extension
  - Watches cursor position and recent edits
  - Captures context window (surrounding code, open files)
       │
       ▼ HTTPS (TLS 1.3) — context is sent to:
       │
  GitLab AI Gateway
  (cloud.gitlab.com or self-hosted for Enterprise)
       │
       ▼ Inference request
       │
  AI Model (GitLab-hosted)
  - Code-specific model (not GPT-4 or Claude directly)
  - Specialised for code completion
       │
       ▼ Completion response (<250ms target)
       │
  IDE Extension
  - Displays grey ghost text suggestion
  - Tab to accept, Esc to dismiss
       │
       ▼
Developer accepts/rejects
```

### What Goes to the Model

- The code surrounding the cursor (context window ~2048 tokens)
- Open file names and language identifiers
- For Enterprise with org-context: additional code from internal repositories

### What Does NOT Go to the Model

- Git credentials
- CI variable values (masked variables)
- Personal access tokens
- Files you haven't opened

---

## 3. MR Summary (Merge Request Summary)

Duo can automatically generate a merge request description when you create an MR. The description is generated from:
- The diff of all changed files
- Commit messages
- Linked issue descriptions (if referenced)

### Usage
1. Open a new MR in the GitLab web UI
2. Click "Generate description with AI" in the description field
3. Review and edit the generated description
4. Submit

The generated description includes:
- What changed (from the diff)
- Why it changed (inferred from commit messages and issue context)
- How to test (suggested test cases based on code changes)

---

## 4. Root Cause Analysis (CI Failure Analysis)

When a CI job fails, Duo can analyse the job log and identify the probable root cause.

### Usage
1. Navigate to a failed CI job
2. Click "Root cause analysis" in the job output view
3. Duo reads the job log and identifies the error

### What Duo Looks For
- Stack traces and error messages
- Environment configuration issues
- Dependency resolution failures
- Test assertion failures (with the failing assertion highlighted)
- Timeout and resource exhaustion patterns

### Example Analysis
```
Failed job: backend-unit-tests
  
Duo Analysis:
  The test TestUserAuth_ExpiredToken failed with:
    "expected status 401, got 200"
  
  This appears to be a regression in the JWT expiry validation logic.
  The test was passing in the previous pipeline (commit abc123).
  
  The failing test is testing the function ValidateToken() in
  internal/auth/jwt.go, lines 45-67.
  
  Suggested next step: Review the changes to jwt.go in this MR,
  specifically around the expiry check on line 52.
```

---

## 5. Explain Vulnerability (Duo Enterprise — Ultimate Only)

When viewing a security finding in the Vulnerability Report or MR security widget, Duo Enterprise can:
1. Explain what the vulnerability is in plain language
2. Show which specific lines of code are affected and why
3. Explain the potential impact (what an attacker could do if exploited)
4. Suggest remediation approaches

### Example

```
Vulnerability: SQL Injection (High Severity)
File: backend/handlers/user.go, line 87

Duo Explanation:
  This is a SQL injection vulnerability. The code constructs a SQL
  query by directly concatenating the user-supplied 'username' parameter
  into the query string without parameterisation.
  
  Affected code:
    query := "SELECT * FROM users WHERE username = '" + username + "'"
  
  Impact:
    An attacker who controls the 'username' parameter could:
    - Bypass authentication by entering: ' OR '1'='1
    - Dump database contents
    - Modify or delete data
    - In some configurations, execute OS commands
  
  Recommended fix:
    Use parameterised queries:
    query := "SELECT * FROM users WHERE username = $1"
    rows, err := db.Query(query, username)
```

---

## 6. Vulnerability Resolution (Duo Enterprise — Ultimate Only)

Beyond explaining a vulnerability, Duo Enterprise can propose a code fix. The fix is presented as a code suggestion that can be applied directly to the affected file.

### How It Works
1. Duo reads the vulnerability details (type, location, severity)
2. Duo reads the affected code file
3. Duo generates a code change that remediates the vulnerability
4. The change is presented as a diff
5. Developer reviews and can apply the fix with one click

### Important Caveats
- The AI-generated fix should always be reviewed by a developer
- Some fixes may change behaviour beyond just the security issue
- Complex vulnerabilities (business logic flaws) may require manual remediation
- The fix addresses the immediate vulnerability but may not address underlying architectural issues

---

## 7. Duo Privacy Posture

Understanding what data GitLab Duo sends to external AI services is critical for regulated industries.

### Data Processing Overview

| Tier | Where AI Runs | Your Code Leaves Your Environment? | Notes |
|------|-------------|-------------------------------------|-------|
| Duo Pro | GitLab-hosted cloud AI | Yes (sent to GitLab's AI infrastructure) | GitLab commits to not using your code for model training |
| Duo Enterprise | Self-hosted AI Gateway option | No (with self-hosted gateway) | Model inference runs in your infrastructure |
| GitLab.com SaaS | GitLab-hosted cloud AI | Yes (processed by GitLab AI) | Standard GitLab.com DPA applies |

### GitLab's Data Commitments (as of 2025)
- Code sent to the AI gateway for suggestions is **not used for model training**
- Data is not shared with third-party AI providers for training purposes
- Data is processed transiently (not stored beyond the request)
- Customers in regulated industries (financial, healthcare) can use Duo Enterprise with self-hosted AI gateway to keep all data on-premises

### Self-Hosted AI Gateway (Enterprise)
For organisations where code cannot leave the corporate network:
1. Deploy the GitLab AI Gateway on-premises or in a private cloud
2. Configure the gateway with licensed AI model weights (available for Ultimate + Enterprise)
3. All Code Suggestions, Duo Chat, and vulnerability analysis run locally
4. No data leaves your infrastructure

---

## Duo Pro vs Enterprise: Feature Comparison

| Feature | Duo Pro | Duo Enterprise | Required Tier |
|---------|---------|----------------|---------------|
| Code Suggestions (IDE) | ✓ | ✓ | Premium+ |
| Duo Chat (general) | ✓ | ✓ | Premium+ |
| Explain Code | ✓ | ✓ | Premium+ |
| Generate Tests | ✓ | ✓ | Premium+ |
| Refactor Code | ✓ | ✓ | Premium+ |
| Fix Code | ✓ | ✓ | Premium+ |
| MR Summary | ✓ | ✓ | Premium+ |
| Root Cause Analysis | ✓ | ✓ | Premium+ |
| Explain Vulnerability | — | ✓ | Ultimate |
| Vulnerability Resolution | — | ✓ | Ultimate |
| Duo Chat in Security Dashboard | — | ✓ | Ultimate |
| Self-hosted AI Gateway | — | ✓ | Ultimate |
| Org-context customisation | — | ✓ | Ultimate |
| GitLab Duo for GitOps | — | ✓ | Ultimate |

**When to choose Duo Pro:** Development teams doing general coding work with no security-specific AI needs.

**When to choose Duo Enterprise:** Security teams, compliance teams, or any team where AI-assisted vulnerability triage and remediation would accelerate their workflow. Also required if data residency requirements prevent code from leaving the corporate network.

---

## Knowledge Check Questions

**Q1 (L2):** A security engineer opens a DAST finding for an XSS vulnerability in the Security Dashboard and clicks "Explain with Duo". The explanation mentions that Duo needs Duo Enterprise. They are currently on Duo Pro. What is the minimum licensing change required to enable this feature?

> **Answer:** The engineer needs **Duo Enterprise** (which requires GitLab Ultimate). Duo Pro (available on Premium or Ultimate) does not include Explain Vulnerability — this feature is exclusive to Duo Enterprise on Ultimate. The licensing change is: add Duo Enterprise seats for the security team (or upgrade the full team from Duo Pro to Duo Enterprise).

**Q2 (L3):** A company processes medical records (HIPAA-covered) and is considering GitLab Duo Pro for their 200-developer team. The security team flags a concern: "Our code contains PHI references and cannot be sent to external cloud services." How should this be addressed?

> **Answer:** The company should implement **Duo Enterprise with the self-hosted AI Gateway**. This requires: (1) GitLab Ultimate license, (2) Duo Enterprise add-on, (3) Deploying the GitLab AI Gateway on-premises or in their private cloud (AWS VPC, Azure VNet, etc.). With this configuration, all Code Suggestions and Duo Chat requests are processed by the locally-deployed AI Gateway — no data leaves the corporate network. The AI model weights are provided by GitLab under the Enterprise license and run entirely within the customer's infrastructure.

**Q3 (L2):** What is Root Cause Analysis in GitLab Duo, and how does it differ from simply reading the error message in the CI job log?

> **Answer:** Root Cause Analysis is an AI-powered analysis of the entire CI job log that goes beyond the raw error message. A simple error message (e.g., `FAIL: TestUserAuth — expected 401, got 200`) identifies the symptom. Duo's Root Cause Analysis adds: (1) context about what changed in this MR that may have caused the regression, (2) identification of the specific file and line number in the codebase that the test is exercising, (3) correlation with previous successful pipelines to identify the regression point, (4) natural language explanation of what the failure means and why it's happening, and (5) suggested next steps for investigation. This reduces the time a developer spends reading and interpreting CI failures.

**Q4 (L3):** A developer uses Duo Chat in the VS Code IDE and asks it to "review my auth function for security vulnerabilities." The function handles JWT validation. What context does Duo have available, and what are the limitations of its analysis compared to a formal SAST scan?

> **Answer:** Context available: the currently open file, the surrounding function, any recently opened/edited files in the same session, and the language/framework context. Limitations vs SAST: (1) Duo Chat's analysis is conversational and non-deterministic — it may catch different issues on repeated queries. SAST applies a fixed, deterministic ruleset. (2) Duo Chat does not produce a structured report that integrates into the Security Dashboard or MR widget — its output is chat text only. (3) SAST runs against the entire codebase cross-referencing data flow between files; Duo Chat's context is limited to the actively open files. (4) SAST findings are tracked in the vulnerability lifecycle (detected → resolved); Duo Chat output is ephemeral. Use Duo Chat for quick interactive exploration and SAST for systematic, reportable, policy-enforced analysis.

**Q5 (L2):** Explain why "Prevent approval by merge request author" is important even in organisations using GitLab Duo. Could an AI assistant introduce a vulnerability, generate its own fix, and approve the MR?

> **Answer:** "Prevent approval by merge request author" is a human process control independent of AI tooling. It prevents the human who wrote the code (or who initiated the AI-assisted code generation) from being the sole approver — regardless of how the code was authored. An AI assistant can suggest code, and a developer can accept those suggestions, but the developer is the **author of record** when they commit and push. The "prevent self-approval" rule prevents that same developer from also approving their own MR. Duo cannot directly approve MRs (it has no CI/CD execution authority) — it can only suggest. The human developer remains responsible for reviewing AI-generated suggestions before accepting, and a separate human reviewer is still required under the approval rules.

---

*See also: [duo-slash-commands-reference.md](./examples/duo-slash-commands-reference.md)*

*Next module: [M08 — Git Internals](../m08-git-internals/README.md)*
