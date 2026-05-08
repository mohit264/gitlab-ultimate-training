# Lab 4 — GitLab Duo AI-Assisted Development

**Module:** M07 — GitLab Duo  
**Duration:** 60 minutes  
**Difficulty:** L2–L3 Applied  
**Track:** Core Platform

---

## Learning Objectives

By the end of this lab you will be able to:

1. Enable and configure GitLab Duo on a project and verify the feature flags are active.
2. Authenticate the GitLab Workflow VS Code extension and confirm Code Suggestions are working.
3. Use Duo Chat slash commands (`/explain`, `/refactor`, `/tests`, `/fix`) to assist with real development tasks.
4. Apply the developer responsibility framework to evaluate AI-generated suggestions before accepting them.
5. Use the Root Cause Analysis feature to diagnose a failing CI pipeline from an MR.
6. Use the "Explain this vulnerability" shortcut in the Security Dashboard to interpret a SAST finding.

---

## Prerequisites

- GitLab Ultimate SaaS account (GitLab Duo requires Ultimate)
- GitLab Duo enabled on your namespace (see Step 1)
- VS Code installed locally
- GitLab Workflow extension installed in VS Code (`gitlab.gitlab-workflow`)
- A project with at least one CI pipeline configured
- Familiarity with Python or JavaScript (the sample code uses Python)

---

## Step-by-Step Instructions

### Step 1 — Enable GitLab Duo on a Project (SaaS)

GitLab Duo must be enabled at the **group level** first, then optionally overridden at the project level.

1. Navigate to your training group: **Group > Settings > GitLab Duo**.
2. Under **GitLab Duo features**, ensure the toggle is set to **On**.
3. If you want to restrict Duo to specific projects, toggle **Use project settings** to On, then navigate to **Project > Settings > GitLab Duo** and enable it there.
4. Confirm the setting was saved: you should see a green "GitLab Duo is enabled" banner at the top of the project.

> **Note for self-managed users:** Duo requires a Duo Pro or Duo Enterprise add-on seat. The setting is at **Admin > GitLab Duo** and then mirrored at the group and project level.

**Verification:** Navigate to any file in your project and open the Web IDE. The Duo Chat panel should appear on the left sidebar as a chat bubble icon.

---

### Step 2 — Install the GitLab Workflow Extension in VS Code and Authenticate

1. Open VS Code. Open the Extensions panel (`Ctrl+Shift+X` / `Cmd+Shift+X`).
2. Search for **"GitLab Workflow"** by GitLab. Install the extension (publisher: `gitlab.gitlab-workflow`).
3. After installation, open the Command Palette (`Ctrl+Shift+P`) and run **"GitLab: Authenticate"**.
4. When prompted, choose **"GitLab.com"** (or your self-managed instance URL).
5. A browser window opens for OAuth. Authorize the extension.
6. Return to VS Code. The status bar should show your GitLab username in the bottom-left corner.
7. Open any `.py` or `.js` file. Start typing a function signature — Code Suggestions should offer completions within 1–2 seconds. If they do not appear, check **Settings > Extensions > GitLab Workflow > AI-assisted code suggestions** is enabled.

**Verification:** Code Suggestions ghost text appears when typing a new function.

---

### Step 3 — Explain a Known Vulnerability with `/explain`

The `solution/` directory contains `vulnerable-app.py` — a small Flask app with three deliberate security issues.

1. Clone or open your training project in VS Code.
2. Copy `solution/vulnerable-app.py` into the root of your project. Commit and push the file.
3. Open `vulnerable-app.py` in VS Code. Select the entire `login()` function (lines 14–28).
4. Right-click the selection and choose **"GitLab Duo: Explain selected code"**. Alternatively, open the Duo Chat panel and type:

   ```
   /explain
   ```

   The selected code is automatically attached.

5. Read the explanation. Duo should identify:
   - SQL injection via string formatting in the query
   - No parameterized query / ORM usage
   - Hardcoded fallback password (security anti-pattern)

6. In the Duo Chat panel, ask a follow-up without a slash command:

   ```
   What is the specific CWE identifier for this SQL injection pattern, and what CVSS v3 base score range would this typically receive?
   ```

7. Record Duo's response. Compare it against NIST NVD for accuracy.

**Trust framework check:** Before proceeding, evaluate the explanation against the checklist in `solution/duo-trust-evaluation-checklist.md`. Is the explanation factually accurate? Does it miss any issues?

---

### Step 4 — Refactor a Complex Function with `/refactor`

1. In `vulnerable-app.py`, locate the `process_report()` function (lines 45–80). This function is intentionally complex: nested conditions, no early returns, and mixed abstraction levels.
2. Select the entire `process_report()` function.
3. Open Duo Chat and type:

   ```
   /refactor
   ```

4. Review the suggestion. Duo should propose:
   - Extraction of the nested condition logic into helper functions
   - Early return / guard clause pattern
   - More descriptive variable names

5. **Apply the trust framework** before accepting the refactored code:
   - Does the refactored version preserve all observable behavior?
   - Does it introduce any new side effects?
   - Are any edge cases (empty input, None values) now handled differently?
   - Does any part of the suggestion touch security-sensitive paths (auth, crypto)?

6. Accept or modify the suggestion. Make at least one deliberate modification to demonstrate you are not blindly accepting AI output.

7. Commit the refactored version with a message that includes `[duo-assisted]` in the body — this creates a searchable audit trail.

---

### Step 5 — Generate Unit Tests with `/tests`

1. In VS Code, open the file containing your refactored `process_report()` function.
2. Select the entire function.
3. Open Duo Chat and type:

   ```
   /tests
   ```

4. Duo will generate a `pytest`-compatible test suite. Review it for:
   - Happy path tests (normal valid input)
   - Edge case tests (empty list, None, boundary values)
   - Error path tests (invalid types, missing keys)

5. Create a new file `test_report_processor.py` and paste the generated tests.
6. Check: are there any tests that test implementation details rather than behavior? (A sign of low-quality test generation.) If so, note what was wrong.
7. Run the tests locally (if you have a Python environment):

   ```bash
   pip install pytest flask
   pytest test_report_processor.py -v
   ```

8. Fix any failing tests — determine whether the failure is in the test code or the production code.

---

### Step 6 — Root Cause Analysis on a Failing CI Pipeline

1. The `solution/` directory contains `failing-pipeline.yml`. Copy this file to your project as `.gitlab-ci.yml` and push it to a new branch called `lab4-rca-test`.
2. Open a Merge Request for this branch targeting `main`.
3. Wait for the pipeline to run. It will fail at the `unit-test` job due to a deliberate import error in the test script.
4. In the MR, scroll down to the pipeline status widget. Click **"Root Cause Analysis"** (this appears as a button next to the failed job, or in the MR AI insights panel).
5. Duo will analyze the job log and provide:
   - The specific error (likely `ModuleNotFoundError`)
   - The root cause (missing dependency in requirements)
   - A suggested fix (add the missing package to `requirements.txt` or install step)
6. Implement the suggested fix on your branch, push it, and verify the pipeline passes.

> **If Root Cause Analysis does not appear:** This feature requires Duo Enterprise or Duo Pro on GitLab 16.2+. On older instances, manually read the job log and use `/explain` on the error output in Duo Chat.

---

### Step 7 — Explain a Vulnerability in the Security Dashboard

1. After the fixed pipeline runs, the SAST scanner will produce findings from `vulnerable-app.py` (the file contains real vulnerability patterns that SAST will detect).
2. Navigate to **Project > Security & Compliance > Vulnerability Report**.
3. Find one of the SAST findings (likely a SQL injection finding).
4. Click on the finding to open the vulnerability detail view.
5. Click **"Explain this vulnerability"** (the GitLab Duo AI button in the vulnerability detail panel).
6. Duo will provide:
   - A plain-language explanation of the vulnerability class
   - How an attacker would exploit it in this specific code
   - Recommended remediation steps specific to the code context
7. Compare this explanation with what you got from manually using `/explain` in Step 3. Note any differences in depth or accuracy.

**Discussion question:** The AI explanation is more detailed in some areas and less in others compared to the manual `/explain` approach. What does this suggest about when to use each approach?

---

### Step 8 — Verification Checklist

Before completing this lab, confirm each item:

- [ ] GitLab Duo is enabled at the group level and confirmed active in a project (green banner or Duo Chat icon visible in Web IDE)
- [ ] VS Code GitLab Workflow extension is authenticated and Code Suggestions are producing completions
- [ ] You used `/explain` on a vulnerable function and documented at least 2 issues Duo identified, plus 1 issue it missed or got wrong
- [ ] You used `/refactor`, applied the trust framework checklist, and committed a modified version of the suggestion (not a verbatim copy)
- [ ] You used `/tests` to generate unit tests and ran them — noting at least 1 test that needed manual correction
- [ ] Root Cause Analysis identified the failing job's root cause and your fix made the pipeline green

---

## Clean-Up

After completing this lab:

1. Delete the `lab4-rca-test` branch.
2. Remove `vulnerable-app.py` from your project's default branch (or keep it in a `training/` subdirectory clearly labeled as intentionally vulnerable).
3. Disable the failing pipeline `.gitlab-ci.yml` by reverting to your working pipeline configuration.

---

## Further Reading

- [GitLab Duo documentation](https://docs.gitlab.com/ee/user/gitlab_duo/)
- [GitLab Workflow VS Code extension](https://marketplace.visualstudio.com/items?itemName=gitlab.gitlab-workflow)
- [Root Cause Analysis documentation](https://docs.gitlab.com/ee/user/project/merge_requests/duo_in_merge_requests.html)
- [OWASP SQL Injection Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/SQL_Injection_Prevention_Cheat_Sheet.html)
