# GitLab Duo Chat — Slash Commands Reference Card

Quick reference for all GitLab Duo Chat slash commands, with example prompts and expected output descriptions.

---

## How Slash Commands Work

In Duo Chat, slash commands are shortcuts that pre-configure the AI's task and context. They can be used in:
- The Duo Chat panel (web UI and IDE extension)
- GitLab CLI: `glab duo ask "/explain <selection>"`

Start any message with `/` to see a command list autocomplete.

---

## Code Commands

### `/explain`

Explains what selected code does in plain language.

**Usage:** Select code in the editor, then type `/explain` or highlight and right-click > Duo > Explain Code.

**Example Prompts:**
```
/explain

/explain why does this function return nil instead of an empty slice?

/explain in terms a junior developer could understand
```

**Expected Output:**
- A paragraph-level explanation of what the code does
- Identification of the algorithm or pattern used
- Explanation of non-obvious parts (e.g., why a particular approach was chosen)
- If the code has issues, Duo may note them

**Example Response Snippet:**
```
This function implements a JWT (JSON Web Token) validation middleware.

It first extracts the Authorization header from the HTTP request. If the
header is missing or doesn't start with "Bearer ", it immediately returns
a 401 Unauthorized response without calling the next handler.

The token is then parsed using the jwt.Parse function with a key function
that returns the signing secret. This validates both the token signature
and the standard claims (expiry, not-before).

Note: The error handling on line 34 uses a type assertion to extract the
JWT validation error, which is good practice for returning specific error
messages to the client without leaking internal implementation details.
```

---

### `/refactor`

Suggests improvements to code quality, readability, or performance without changing external behaviour.

**Usage:** Select code and type `/refactor`, optionally with a specific focus.

**Example Prompts:**
```
/refactor

/refactor to reduce nesting and improve readability

/refactor to use the repository pattern instead of direct DB calls

/refactor this function to be more testable by extracting dependencies
```

**Expected Output:**
- A rewritten version of the selected code
- Explanation of each change made and why
- Any trade-offs or considerations (e.g., "this change increases memory allocation but improves readability")

---

### `/tests`

Generates unit test cases for the selected code.

**Usage:** Select a function or class and type `/tests`.

**Example Prompts:**
```
/tests

/tests using pytest with fixtures

/tests including edge cases for empty input, null values, and maximum length

/tests that cover the error paths, not just the happy path
```

**Expected Output:**
- Complete test file (or additions to existing test file) in the project's testing framework
- Tests for: happy path, error cases, boundary conditions, null/empty inputs
- Comments explaining the purpose of each test case

**Example Response Snippet:**
```python
import pytest
from unittest.mock import Mock, patch
from myapp.auth.jwt import validate_token, InvalidTokenError

class TestValidateToken:
    """Tests for the JWT validation middleware."""
    
    def test_valid_token_returns_user(self, valid_jwt_token, mock_user):
        """Happy path: valid token should return the decoded user."""
        result = validate_token(valid_jwt_token)
        assert result.user_id == mock_user.id
    
    def test_expired_token_raises_error(self, expired_jwt_token):
        """Expired tokens should raise InvalidTokenError, not return None."""
        with pytest.raises(InvalidTokenError, match="token has expired"):
            validate_token(expired_jwt_token)
    
    def test_tampered_signature_rejected(self, tampered_jwt_token):
        """Tokens with invalid signatures must be rejected."""
        with pytest.raises(InvalidTokenError, match="invalid signature"):
            validate_token(tampered_jwt_token)
    
    def test_empty_token_raises_error(self):
        """Empty string should raise, not return None (prevents silent failures)."""
        with pytest.raises(InvalidTokenError):
            validate_token("")
    
    def test_none_token_raises_type_error(self):
        """None input should raise TypeError, not cause AttributeError."""
        with pytest.raises(TypeError):
            validate_token(None)
```

---

### `/fix`

Identifies and fixes a bug in the selected code.

**Usage:** Select code with a known or suspected bug and type `/fix`.

**Example Prompts:**
```
/fix

/fix the off-by-one error in the pagination logic

/fix the race condition in the goroutine

/fix this so it handles the case where the API returns a 429 rate limit response
```

**Expected Output:**
- Identification of the bug (what it is and why it's a bug)
- The fixed code
- Explanation of what was changed and why the fix works

---

## Context-Specific Commands

### `/ask` (with file/MR context)

Asks a question about the current context (file, MR, issue, job).

**Usage:** Open Duo Chat while viewing a specific resource, then use `/ask`.

**Example Prompts (in MR context):**
```
/ask what is the overall change this MR makes?

/ask are there any potential performance issues introduced in this MR?

/ask what test coverage is missing for the changes in this MR?

/ask does this MR follow the project's coding conventions?
```

**Example Prompts (in failed CI job context):**
```
/ask why did this job fail?

/ask what environment variable is likely missing?

/ask has this test failed in previous pipelines?
```

---

### `/summarize` (Issue / MR)

Generates a concise summary of a long issue or MR discussion.

**Usage:** Open a long issue or MR with many comments and type `/summarize`.

**Example Prompts:**
```
/summarize

/summarize the key decisions made in this discussion

/summarize the unresolved concerns raised in the comments
```

**Expected Output:**
- 3–5 bullet points summarising the main discussion points
- Identification of any unresolved disagreements
- Summary of the final decision or next steps

---

## Security Commands (Duo Enterprise — Ultimate Only)

### Explain Vulnerability

**Usage:** Open a vulnerability in the Security Dashboard or MR security widget, click "Explain with AI" or type in the Duo Chat panel with vulnerability context active.

**Example Prompts:**
```
Explain this vulnerability

What is the impact of this SQL injection if exploited?

What is the CVSS score and what does it mean in practical terms?

Which OWASP Top 10 category does this vulnerability fall into?
```

**Expected Output:**
- Plain-language explanation of the vulnerability class
- Specific explanation of how the vulnerable code is exploitable
- Real-world impact description
- Reference to CVE (if applicable)
- Suggested remediation approach

---

### Vulnerability Resolution

**Usage:** From a vulnerability detail view, click "Resolve with AI" to receive a code change proposal.

**Example Prompts:**
```
Suggest a fix for this vulnerability

Provide a fix that doesn't change the function's public interface

Suggest a fix and explain why it prevents the vulnerability
```

**Expected Output:**
- A diff showing the proposed code change
- Line-by-line explanation of what changed and why
- Note about any behaviour changes the fix introduces
- Test cases to verify the fix (if appropriate)

---

## General Knowledge Commands

### Asking About GitLab Features

Duo Chat has deep knowledge of GitLab documentation and can answer questions about GitLab configuration.

**Example Prompts:**
```
How do I set up a protected branch that requires 2 approvals and no direct pushes?

What is the difference between parent-child pipelines and multi-project pipelines?

How do I configure DAST in my pipeline to scan an authenticated endpoint?

What CI variable should I use to get the merge request IID?

How do I add a CODEOWNERS rule that requires 2 specific users to approve?
```

---

## Productivity Tips

### Tip 1: Be Specific About Language/Framework
Instead of: `/tests`
Use: `/tests using pytest with the factory_boy fixture library`

### Tip 2: Provide Context for Refactoring Goals
Instead of: `/refactor`
Use: `/refactor to make this function pure (no side effects) so it can be unit tested without mocking the database`

### Tip 3: Ask for Reasoning
Append "and explain why" to any command to get the reasoning behind suggestions. This is especially valuable for security and architecture questions.

### Tip 4: Iterate
Duo Chat retains conversation context within a session. Ask a follow-up question after an `/explain` response to drill deeper:
```
User:  /explain
Duo:   [explanation of complex caching logic]
User:  Why did the original author use a sliding window instead of a fixed window here?
Duo:   [contextual follow-up explanation]
```

### Tip 5: Use IDE Integration for Maximum Context
When using Duo Chat in VS Code or JetBrains, Duo has access to the files you have open in your editor (not just the selected code). Open related files before asking questions to get more accurate cross-file analysis.

---

## Limitations to Be Aware Of

| Limitation | Impact | Workaround |
|------------|--------|-----------|
| Context window (~8k tokens) | Very large files may be truncated | Select only the relevant function/class |
| No execution access | Duo cannot run code or tests | Review all suggestions manually |
| Training data cutoff | May not know about very recent library versions | Verify recommendations against official docs |
| Non-deterministic | Same prompt may yield different responses | Run multiple times, compare |
| No project-wide analysis (Duo Pro) | Cross-file analysis limited | Use Duo Enterprise with org-context for broader analysis |
| Cannot access CI runtime | Job environment variables not available | Duo sees the YAML config, not runtime state |
