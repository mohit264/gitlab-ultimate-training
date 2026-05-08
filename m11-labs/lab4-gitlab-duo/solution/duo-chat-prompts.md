# GitLab Duo Chat — Worked Example Prompts Reference

**Purpose:** A curated reference of 10 Duo Chat prompt patterns with slash commands, exact prompt text, and what a useful response looks like. Use these as templates when you are unsure how to phrase a request.

**Note:** Duo Chat responses are non-deterministic. The "good response" descriptions below describe the characteristics of a high-quality response, not a verbatim expected output.

---

## 1. `/explain` — Understand a Vulnerability

**When to use:** You have selected a block of code in your editor and want Duo to explain what it does and any security concerns.

**Slash command:**
```
/explain
```

**Exact prompt (after selection):**
```
/explain

Focus specifically on the security implications of this code. Identify:
1. What vulnerability class (if any) does this code represent?
2. What is the CWE identifier?
3. How would an attacker exploit this in a real application?
4. What is the minimum change needed to fix it?
```

**Sample code to test with:**
```python
def get_user(username):
    query = "SELECT * FROM users WHERE username = '" + username + "'"
    result = db.execute(query)
    return result.fetchone()
```

**What a good response looks like:**
- Identifies this as SQL Injection (CWE-89)
- Explains the attack vector: an attacker provides `' OR '1'='1` as the username
- Shows the injected query: `SELECT * FROM users WHERE username = '' OR '1'='1'`
- Recommends parameterized queries: `db.execute("SELECT * FROM users WHERE username = ?", (username,))`
- Mentions that the fix applies to all database drivers (SQLite, PostgreSQL, MySQL)

**Red flags in a poor response:**
- Does not name the CWE
- Recommends input sanitization (e.g., escaping quotes) as the primary fix rather than parameterization
- Does not show the corrected code

---

## 2. `/explain` — Understand a Complex Algorithm

**When to use:** You encounter unfamiliar code in a codebase you are onboarding to.

**Exact prompt:**
```
/explain

Explain this function as if I am a mid-level engineer who is new to this codebase.
Include:
1. What problem this function solves
2. The algorithm or pattern it uses (name it if it has a formal name)
3. What the inputs and outputs mean in business terms
4. Any non-obvious side effects
```

**What a good response looks like:**
- Opens with a one-sentence plain-language summary (e.g., "This function implements a sliding-window rate limiter")
- Names the algorithm/pattern explicitly
- Translates parameter names into business-domain meaning (e.g., "`window_size` is the number of seconds in the rate-limiting window")
- Mentions side effects like Redis writes or file I/O that might not be obvious

---

## 3. `/refactor` — Improve a Complex Function

**When to use:** A function has grown too long, has too many nested conditions, or violates the single-responsibility principle.

**Exact prompt:**
```
/refactor

Refactor this function to:
1. Use early returns / guard clauses to reduce nesting
2. Extract each logical step into a named helper function
3. Improve variable names to be self-documenting
4. Maintain identical observable behavior (same inputs → same outputs and side effects)

After the refactored code, provide a brief explanation of each change and why it improves readability or maintainability.
```

**What a good response looks like:**
- Provides the full refactored function, not just a description of what to change
- Introduces 2–3 named helper functions with descriptive names
- Includes a brief paragraph explaining the rationale for each structural change
- Does not change error handling or exception types (behavioral equivalence preserved)

**Red flags in a poor response:**
- Changes the function signature without noting it
- Removes error handling silently
- Only adds comments to the original code without structural improvement

---

## 4. `/tests` — Generate Unit Tests

**When to use:** You have written or refactored a function and want a starter test suite.

**Exact prompt:**
```
/tests

Generate a pytest test suite for this function. Include:
1. A test for the happy path with typical valid inputs
2. Tests for all documented edge cases (empty input, None, boundary values)
3. Tests that verify the function raises the correct exception type for invalid inputs
4. Tests for any documented side effects (file writes, HTTP calls — mock these)

Use pytest fixtures for any shared setup. Add docstrings to each test explaining what it is testing and why.
```

**What a good response looks like:**
- Generates a `test_<function_name>.py` file with `import pytest` at the top
- Uses `pytest.fixture` for shared setup
- Each test function name follows `test_<function>_<scenario>` naming convention
- Edge case tests include at least: empty string, None, very large value, negative number (where applicable)
- HTTP/database calls are mocked with `unittest.mock.patch` or `pytest-mock`

---

## 5. `/fix` — Fix a Specific Bug

**When to use:** You have a failing test or error message and want help diagnosing the fix.

**Exact prompt:**
```
/fix

This function is failing with the following error:

TypeError: '<' not supported between instances of 'NoneType' and 'int'

The error occurs when the input list contains None values. Fix the function to:
1. Handle None values gracefully (skip them, or raise a descriptive ValueError)
2. Not change the return type or behavior for valid inputs
3. Add a comment explaining why the None check was added
```

**What a good response looks like:**
- Identifies the exact line where the comparison fails
- Presents two options: skip None values vs. raise a descriptive error (with trade-off explanation)
- Provides the fixed code with the comment as requested
- Notes whether any existing tests need updating

---

## 6. Root Cause Analysis — CI Pipeline Failure

**When to use:** A CI job has failed and you want to understand why from the job log output.

**How to access:** In a failing MR, click the "Root Cause Analysis" button in the pipeline widget (GitLab 16.2+). Alternatively, paste the job log into Duo Chat manually:

**Exact prompt (for manual approach):**
```
This is the output from a failing GitLab CI job. Identify:
1. The exact error message and the line number where the failure occurred
2. The root cause (not just the symptom)
3. Whether the failure is in the application code, the test, the CI configuration, or the environment
4. The specific change needed to fix it
5. Whether this failure would also occur in production

<paste job log here>
```

**What a good response looks like:**
- Quotes the specific error line from the log
- Distinguishes between the symptom ("ModuleNotFoundError: No module named 'requests'") and the root cause ("the install step does not run `pip install -r requirements.txt` before the test step")
- Provides the exact fix: the specific `pip install` command or the corrected `.gitlab-ci.yml` snippet
- Notes if the fix requires a pipeline variable or a secret to be configured in GitLab

---

## 7. Explain a Merge Request Diff

**When to use:** You are reviewing an MR from a colleague and want Duo's help understanding the changes before you comment.

**How to access:** In the MR, click the "Summarize changes" or "Review changes" Duo button in the MR overview.

**Exact prompt (Duo Chat, with MR context):**
```
Summarize the changes in this merge request. For each changed file:
1. What was the original behavior?
2. What is the new behavior?
3. Are there any potential regression risks?
4. Are there any changes to error handling that could affect production reliability?
```

**What a good response looks like:**
- Provides a file-by-file summary, not just a high-level paragraph
- Calls out non-obvious changes (e.g., "The timeout was changed from 30s to 5s — this may cause failures in slow network environments")
- Explicitly states when a change is a pure refactor with no behavioral change
- Does not confuse removed lines (red) with added lines (green)

---

## 8. Suggest Security Improvements

**When to use:** You want a broad security review of a file, not just an explanation of a specific vulnerability.

**Exact prompt:**
```
Review this file for security issues. For each issue found:
1. State the vulnerability class and CWE identifier
2. Rate the severity: Critical / High / Medium / Low (use OWASP risk rating criteria)
3. Show exactly which line(s) are affected
4. Provide a code snippet showing the fixed version
5. Note any security improvements that would be "nice to have" but are not strictly vulnerabilities

Do not include issues that are only style problems, not security issues.
```

**What a good response looks like:**
- Returns a numbered list of distinct issues, not a single paragraph
- Uses the exact severity vocabulary (Critical/High/Medium/Low) as requested
- For each issue, includes a before/after code comparison
- The "nice to have" section contains items like "add rate limiting" or "add security headers" that are hardening improvements rather than vulnerabilities

---

## 9. Generate Pipeline YAML

**When to use:** You need a starting `.gitlab-ci.yml` template for a specific project type.

**Exact prompt:**
```
Generate a GitLab CI/CD pipeline configuration for a Python Flask application that:
1. Runs on GitLab 17.x with the standard GitLab-maintained job templates
2. Has four stages: test, security, build, deploy
3. In the test stage: runs pytest with coverage and fails if coverage drops below 80%
4. In the security stage: runs SAST using the GitLab SAST template, only on MR pipelines (use rules:)
5. In the build stage: builds a Docker image and pushes to the GitLab Container Registry
6. In the deploy stage: deploys to a staging environment, only on commits to main

Use include: with GitLab's component templates where appropriate. Add a comment above each job explaining why it is configured that way.
```

**What a good response looks like:**
- Valid YAML with correct indentation
- Uses `include:` with `template:` for SAST rather than copy-pasting the scanner configuration
- Uses `rules:` correctly: `if: $CI_PIPELINE_SOURCE == "merge_request_event"` for SAST
- The Docker build job uses `$CI_REGISTRY_IMAGE:$CI_COMMIT_SHA` as the image tag
- The deploy job uses `environment:` to create a named GitLab environment (enabling deployment tracking)

---

## 10. Document an Undocumented Function

**When to use:** A codebase has functions with no docstrings or inline comments, and you need to add documentation before a code review or handover.

**Exact prompt:**
```
Write a docstring for this function in Google-style docstring format. Include:
1. A one-sentence summary of what the function does
2. Args: each parameter with its type, description, and any constraints (e.g., must be positive, cannot be None)
3. Returns: the return type and what it represents
4. Raises: any exceptions the function raises and under what conditions
5. Example: a brief usage example with realistic values

Do not describe the implementation — describe the contract (what goes in, what comes out, what can go wrong).
```

**What a good response looks like:**
- Opens with a clear, active-voice summary sentence ("Processes a batch of user records and returns a list of validation errors.")
- Args section uses Python type annotations in the docstring (e.g., `user_id (int): The numeric user identifier. Must be a positive integer.`)
- Raises section lists actual exception types, not generic descriptions
- The example uses realistic-looking values, not placeholder strings like `"example_input"`

---

## General Prompt Quality Tips

**Be specific about format:**
Duo Chat responds better when you specify the desired output format explicitly. "Return a numbered list" produces more scannable output than an open-ended request.

**Provide context:**
For questions about code in a specific framework (Flask, Django, Rails), name the framework. For infrastructure code, name the platform (AWS, GCP, Kubernetes). Duo uses this to apply relevant conventions.

**Iterate:**
If the first response is too high-level, follow up with: "That was a good overview. Now go deeper on point 3 — show me the exact code change with line numbers."

**Disconfirm before accepting:**
For security-sensitive suggestions, ask: "What edge cases does this fix NOT handle? What assumptions does it rely on?" This surfaces limitations the first response may not volunteer.

**Ask for alternatives:**
"Show me two other approaches to solving this problem and compare the trade-offs" produces richer learning than accepting the first suggestion.
