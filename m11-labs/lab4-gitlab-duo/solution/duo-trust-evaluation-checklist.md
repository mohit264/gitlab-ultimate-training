# GitLab Duo — AI-Generated Code Trust Evaluation Checklist

**Purpose:** Use this checklist before accepting any AI-generated code suggestion from GitLab Duo Code Suggestions or Duo Chat. The developer is always responsible for code they commit, regardless of its origin.

**Reference:** GitLab Duo Developer Responsibility Framework (M07)

---

## How to Use This Checklist

For every AI-generated suggestion you are considering accepting:

1. Work through each section below.
2. For any item that raises a concern, pause and investigate before accepting.
3. If you modify the suggestion to address a concern, document your reasoning in the commit message body.
4. "Accept with modifications" is a valid and expected outcome — it demonstrates responsible use.

---

## Section 1: Security Review

### 1.1 Input Handling

- [ ] Does the generated code accept user-supplied input (HTTP parameters, form fields, CLI arguments, environment variables, file contents)?
- [ ] If yes: is every input validated before use? Check for type coercion, length limits, and allowlist validation.
- [ ] Does the code construct any dynamic queries (SQL, LDAP, XPath, shell commands) using string concatenation or f-strings rather than parameterized statements?
- [ ] Does the code render user input into HTML, templating engines, or JavaScript contexts without escaping?
- [ ] Does the code deserialize data from untrusted sources (pickle, YAML.load(), XML with external entities)?

### 1.2 Authentication and Authorization

- [ ] Does the code make an access control decision? If yes, verify the logic against your access control model — AI models frequently invert conditions or skip edge cases.
- [ ] Are any secrets, API keys, tokens, or passwords hardcoded in the generated code? Search for string literals longer than 16 characters that look random.
- [ ] Does the code implement cryptography? If yes, verify it uses a well-supported library (e.g., `cryptography`, `bcrypt`) rather than a custom implementation. AI models sometimes generate subtly broken crypto.
- [ ] Does the code reference a JWT, session token, or OAuth token? Verify signature verification is present and not disabled.

### 1.3 Dependency and Import Safety

- [ ] Does the generated code import any new libraries not already in your project? If yes, verify:
  - The package name exactly matches the intended library (typosquatting risk)
  - The package is actively maintained (check PyPI/npm last publish date)
  - The package has no known critical CVEs in the version that would be resolved

### 1.4 Error Handling and Information Leakage

- [ ] Does the code expose stack traces, internal paths, database schema details, or configuration values in error responses visible to end users?
- [ ] Does the code log sensitive data (passwords, tokens, PII) to stdout, stderr, or log files?

---

## Section 2: Correctness Checks

### 2.1 Behavioral Equivalence (for Refactoring Suggestions)

- [ ] Does the refactored code produce the same output for all valid inputs as the original?
- [ ] Are all code paths from the original present in the refactored version? Verify by mentally tracing the original's branches against the new code.
- [ ] If the original code had side effects (writes to files, sends HTTP requests, modifies global state), are all of them preserved in the same order?
- [ ] Does the refactored code handle `None`, empty strings, empty collections, and zero values the same way as the original?

### 2.2 Edge Case Coverage (for Generated Tests)

- [ ] Do the generated tests cover the empty/null input case?
- [ ] Do the generated tests cover boundary values (minimum valid, maximum valid, just-outside-maximum)?
- [ ] Do the generated tests cover error paths (expected exceptions, invalid types)?
- [ ] Do the generated tests assert on return values and side effects, or only that no exception is raised? (Tests that only check "no crash" have low value.)
- [ ] Are any test assertions obviously wrong (e.g., `assert result == None` when the function should return a list)?

### 2.3 Performance

- [ ] Does the generated code introduce any N+1 query patterns (a database query inside a loop)?
- [ ] Does the generated code create unnecessary intermediate data structures (e.g., building a full list when only the first element is needed)?
- [ ] For code in a hot path: does the suggestion change the asymptotic complexity? If it changes from O(n) to O(n²), flag it for review.

---

## Section 3: Licence and Copyright Considerations

### 3.1 Code Origin

GitLab Duo Code Suggestions is trained on a large corpus of code. While GitLab has taken steps to filter training data, there is a non-zero chance that a suggestion closely matches existing copyrighted code.

- [ ] Is the generated block longer than ~20 lines? If yes, search for distinctive identifier names or comment strings in GitHub/GitLab public search to check for exact matches.
- [ ] Does the suggestion include comments in a style that suggests copy-paste from documentation (e.g., `// Copyright (c)`, `# Licensed under`)? Remove or replace these before committing.
- [ ] Does the suggestion use a distinctive algorithm that is known to be patented? (Rare, but applicable for cryptographic or compression algorithms.)

### 3.2 Third-Party Imports

- [ ] Review the licence of any new dependency the generated code imports. Your project's own licence may be incompatible:
  - MIT/Apache-2.0 projects: can use MIT, Apache-2.0, BSD-2-Clause, BSD-3-Clause dependencies safely
  - MIT/Apache-2.0 projects: using a GPL-3.0 dependency creates a licence compatibility conflict in distributed software
  - Proprietary projects: GPL and AGPL dependencies are generally incompatible; LGPL may be acceptable depending on usage type

---

## Section 4: Compliance-Sensitive Code Paths

### 4.1 Data Handling

Complete this section if the code handles Personally Identifiable Information (PII), payment card data (PCI DSS scope), or protected health information (HIPAA/GDPR scope).

- [ ] Does the generated code store PII to a database or file system? Verify encryption at rest requirements are met.
- [ ] Does the generated code transmit PII? Verify TLS is enforced and the destination endpoint is in the approved data processor list.
- [ ] Does the generated code log any fields that are classified as PII in your data classification policy?
- [ ] If the code touches payment data: does it ever store, log, or transmit the full PAN (card number)? This is prohibited under PCI DSS Requirement 3.

### 4.2 Change Management

- [ ] Has the change been reviewed by a human peer before merge? AI assistance does not replace peer review; it should be disclosed in the MR description.
- [ ] If your organization requires a security review for code that modifies authentication, authorization, or cryptographic functions: has this review been requested?
- [ ] Is the use of AI assistance in this code change disclosed in the MR? Some organizations require disclosure for compliance purposes. The recommended practice is to include `[duo-assisted]` in the commit message body.

---

## Quick Checklist (30-Second Version for Small Suggestions)

For small suggestions (< 10 lines, no security-sensitive paths):

- [ ] No hardcoded secrets or credentials
- [ ] No SQL/command/HTML construction via string concatenation
- [ ] No new imports of unrecognized packages
- [ ] Behavioral outcome matches what you intended
- [ ] At least a 5-second read-through before accepting

---

## Template: Commit Message for Duo-Assisted Code

```
<short summary of what changed>

This change was developed with GitLab Duo assistance. The AI suggestion was
reviewed against the Duo Trust Evaluation Checklist before acceptance.

Changes made to the AI suggestion:
- <describe modification 1>
- <describe modification 2>

Trust checklist applied: security (Section 1), correctness (Section 2).
Licence review: not required (no new dependencies added).

[duo-assisted]
```
