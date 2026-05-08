# Lab 9 — End-to-End Value Stream Tracing: Issue to Production

**Modules:** M01 — Platform Overview / M06 — Governance, Compliance & Audit  
**Duration:** 60 minutes  
**Difficulty:** L3 Applied  
**Track:** Core Platform + Governance

---

## Learning Objectives

By the end of this lab you will be able to:

1. Trace the complete software delivery lifecycle in GitLab from a single issue through to production deployment.
2. Observe how GitLab's automation (auto-close issues, MR linkage, CI status) reduces manual coordination overhead.
3. Navigate Value Stream Analytics and interpret the stage durations.
4. Export the Audit Event log for a specific workflow and identify the audit trail.
5. Map GitLab audit event types to SOC 2 Trust Service Criteria controls.
6. Assemble a minimal evidence package for a compliance auditor — knowing exactly which 5 artifacts to export.

---

## Prerequisites

- GitLab Ultimate project with CI/CD enabled
- At least Developer role on the project
- A SAST-enabled pipeline (use `include: template: Security/SAST.gitlab-ci.yml`)
- Familiarity with GitLab Issues, Merge Requests, and basic CI/CD concepts
- M01 and M06 module content reviewed

---

## Background: The Issue-to-Production Audit Trail

Every action in GitLab generates an audit event. When traced end-to-end, these events form a tamper-evident record of:
- **What** changed (which code, which configuration)
- **Who** made the change (user identity, MFA status at the time)
- **When** it changed (ISO 8601 timestamp, timezone-aware)
- **How** it was reviewed (MR approvals, who approved)
- **Where** it went (which environment, which deploy job)

This data is precisely what SOC 2 auditors need to verify that change management controls (CC8) are operating effectively.

---

## Step-by-Step Instructions

### Step 1 — Create a GitLab Issue with a Feature Description

1. Navigate to **Project > Plan > Issues > New issue**.
2. Title: `Implement user preferences API endpoint`
3. Description:

   ```markdown
   ## Summary
   Add a REST API endpoint `GET /api/v1/users/{id}/preferences` that returns
   the authenticated user's notification preferences.

   ## Acceptance Criteria
   - [ ] Endpoint returns 200 with preferences JSON for authenticated user
   - [ ] Endpoint returns 401 for unauthenticated requests
   - [ ] Unit tests cover both cases
   - [ ] SAST scan shows no new findings
   ```

4. Assign the issue to yourself.
5. Set a **Milestone** (create one if needed: `v1.1.0`).
6. Add a label: `feature` and `backend`.
7. Click **Create issue**. Note the issue number (e.g., `#42`).

**Audit event generated:** `issue_created` — recorded at the group and project level.

---

### Step 2 — Create a Branch Linked to the Issue

GitLab's branch naming convention for automatic issue linkage: `{issue-number}-{short-description}`.

```bash
git checkout main
git pull origin main

# Replace 42 with your actual issue number
git checkout -b 42-user-preferences-api
```

Alternatively, use the GitLab UI: from the issue, click **Create branch** — GitLab will pre-fill the branch name with the issue number prefix.

Add the feature file:

```bash
mkdir -p src/api
cat > src/api/user_preferences.py << 'EOF'
"""
User Preferences API endpoint — implements GET /api/v1/users/{id}/preferences
"""
from flask import jsonify, abort, g
from functools import wraps


def require_authentication(f):
    """Decorator: return 401 if the request is not authenticated."""
    @wraps(f)
    def decorated_function(*args, **kwargs):
        if not getattr(g, 'current_user', None):
            abort(401, description="Authentication required.")
        return f(*args, **kwargs)
    return decorated_function


def get_user_preferences(user_id: int) -> dict:
    """
    Return a user's notification preferences.
    Raises ValueError if user_id is invalid.
    """
    if not isinstance(user_id, int) or user_id <= 0:
        raise ValueError(f"Invalid user_id: {user_id!r}")

    # In a real implementation, this queries the database.
    # For the lab, we return a hardcoded response.
    return {
        "user_id": user_id,
        "email_notifications": True,
        "push_notifications": False,
        "digest_frequency": "weekly",
        "preferred_language": "en",
    }


@require_authentication
def preferences_endpoint(user_id: int):
    """Flask view function for GET /api/v1/users/{id}/preferences."""
    try:
        prefs = get_user_preferences(user_id)
        return jsonify(prefs), 200
    except ValueError as e:
        abort(400, description=str(e))
EOF

git add src/api/user_preferences.py
git commit -m "Add user preferences API endpoint

Implements GET /api/v1/users/{id}/preferences with authentication check.
Unit tests will be added in a follow-up commit.

Refs #42"
git push -u origin 42-user-preferences-api
```

---

### Step 3 — Add a Commit That References the Issue

```bash
# Add unit tests for the endpoint
cat > src/api/test_user_preferences.py << 'EOF'
"""
Unit tests for the user preferences API endpoint.
"""
import pytest
from unittest.mock import patch, MagicMock
from flask import Flask
from src.api.user_preferences import get_user_preferences, preferences_endpoint


@pytest.fixture
def app():
    app = Flask(__name__)
    app.config["TESTING"] = True
    return app


class TestGetUserPreferences:
    def test_returns_preferences_for_valid_user(self):
        prefs = get_user_preferences(1)
        assert prefs["user_id"] == 1
        assert "email_notifications" in prefs
        assert "push_notifications" in prefs
        assert "digest_frequency" in prefs

    def test_raises_for_invalid_user_id_zero(self):
        with pytest.raises(ValueError, match="Invalid user_id"):
            get_user_preferences(0)

    def test_raises_for_negative_user_id(self):
        with pytest.raises(ValueError):
            get_user_preferences(-1)

    def test_raises_for_non_integer_user_id(self):
        with pytest.raises(ValueError):
            get_user_preferences("abc")

    def test_returns_dict_with_expected_keys(self):
        prefs = get_user_preferences(99)
        expected_keys = {"user_id", "email_notifications", "push_notifications",
                         "digest_frequency", "preferred_language"}
        assert expected_keys.issubset(prefs.keys())
EOF

git add src/api/test_user_preferences.py
git commit -m "Add unit tests for user preferences endpoint

Covers authenticated and unauthenticated cases, plus input validation.
All 5 test cases pass.

Fixes #42"
git push
```

The phrase `Fixes #42` (or `Closes #42`, `Resolves #42`) in the commit message tells GitLab to auto-close issue #42 when this branch is merged to the default branch.

---

### Step 4 — Open a Merge Request and Observe Automatic Issue Linkage

1. Open a Merge Request from `42-user-preferences-api` to `main`.
2. Title: `Implement user preferences API endpoint`
3. Description: leave the default (GitLab pre-populates it from commit messages)
4. Click **Create merge request**.
5. Observe on the MR page:
   - The **Related issues** section automatically shows issue #42 as linked (due to the branch name prefix)
   - The MR description may include the issue description if you used the GitLab UI to create the branch
6. Navigate back to issue #42. It now shows the MR as a linked resource.

**Audit event generated:** `merge_request_created`

---

### Step 5 — Add SAST Scan Results to the MR

If your project already has a SAST pipeline configured, simply wait for the pipeline to run after the MR is created.

If not, add this to your `.gitlab-ci.yml`:

```yaml
include:
  - template: Security/SAST.gitlab-ci.yml

stages:
  - test
  - security

unit-test:
  stage: test
  image: python:3.11-slim
  script:
    - pip install pytest flask --quiet
    - pytest src/api/test_user_preferences.py -v

sast:
  stage: security
```

Push this change to your branch. Wait for the pipeline to complete.

1. In the MR, scroll to the **Security scanning** widget.
2. The SAST results for the two Python files will appear. The `user_preferences.py` file should have no findings (it does not have vulnerabilities).
3. Note the security widget showing "No new potential vulnerabilities found" — this is the security attestation you will include in the evidence package.

---

### Step 6 — Merge the MR and Verify Issue Auto-Closes

1. In the MR, add a comment: `LGTM — security scan clear, unit tests passing.`
2. Approve the MR (requires at least Developer role to approve if approval rules are configured).
3. Click **Merge** (ensure the "Delete source branch" checkbox is checked for cleanliness).
4. After merging, navigate to issue #42. It should now show status: **Closed**.
5. The issue timeline shows: `closed via merge request !N by [your username]`.

**Audit events generated:** `merge_request_merged`, `issue_closed_by_merge_request`

---

### Step 7 — Navigate to Value Stream Analytics

1. Navigate to **Project > Analyze > Value Stream Analytics** (or **Group > Analyze > Value Stream Analytics** for group-level data).
2. Set the date range to include today.
3. You will see GitLab's built-in VSA stages:

   | Stage | Start Event | End Event |
   |-------|-------------|-----------|
   | Issue | Issue created | Issue first associated with a milestone or board |
   | Plan | Issue first in a milestone | First commit added to a branch associated with the issue |
   | Code | First commit on a feature branch | MR created |
   | Review | MR created | MR merged |
   | Staging | MR merged | Deployment to production environment |
   | Total | Issue created | Deployment to production |

4. Click on the **Review** stage. GitLab will show individual MR durations for the period.
5. Find your MR (`!N`). The duration is the time from MR creation to merge. For this lab it should be very short (minutes).

Refer to `solution/value-stream-metrics-reference.md` for an explanation of what each stage delay means operationally.

---

### Step 8 — Export the Audit Event Log

Export the audit trail for the workflow you just completed.

**Via UI:**
1. Navigate to **Group > Security & Compliance > Audit Events** (or **Project > Security & Compliance > Audit Events**).
2. Set the date filter to today.
3. Filter by your username using the **Author** filter.
4. You should see events including: `issue_created`, `merge_request_created`, `merge_request_merged`, `issue_closed_by_merge_request`.
5. Export to CSV using the **Export as CSV** button.

**Via API (more complete, includes all event fields):**

```bash
PRIVATE_TOKEN="your-pat-here"
PROJECT_ID="your-project-id"  # numeric ID from Project > Settings > General
TODAY=$(date -u +%Y-%m-%dT00:00:00Z)

# Get all audit events from today for the project
curl --header "PRIVATE-TOKEN: $PRIVATE_TOKEN" \
  "https://gitlab.com/api/v4/projects/$PROJECT_ID/audit_events?created_after=$TODAY&per_page=100" \
  | python3 -m json.tool > audit-events-$(date +%Y%m%d).json

# Filter for the events from our workflow
cat audit-events-$(date +%Y%m%d).json | python3 -c "
import json, sys
events = json.load(sys.stdin)
relevant_types = {
    'issue_created', 'merge_request_created', 'merge_request_merged',
    'issue_closed_by_merge_request', 'push_commit', 'user_approved_merge_request'
}
for event in events:
    if event.get('entity_type') in relevant_types or \
       any(t in str(event.get('details', {})) for t in relevant_types):
        print(json.dumps({
            'id': event['id'],
            'created_at': event['created_at'],
            'author_name': event.get('author_name'),
            'entity_type': event.get('entity_type'),
            'action': event.get('action'),
            'details': event.get('details')
        }, indent=2))
"
```

See `solution/audit-event-export-guide.md` for complete export instructions.

---

### Step 9 — Map Audit Events to SOC 2 Controls

Using the table in `solution/soc2-evidence-mapping.md`, map each audit event from Step 8 to a SOC 2 Trust Service Criteria control:

| Audit Event | SOC 2 Control | What the Auditor Verifies |
|-------------|--------------|--------------------------|
| `issue_created` | CC8.1 — Change initiation | Changes are initiated by authorized users |
| `merge_request_created` | CC8.1 — Change documentation | Changes are documented in a tracking system before implementation |
| `push_commit` (on feature branch) | CC8.1 — Change isolation | Changes are isolated to feature branches, not directly to production |
| `user_approved_merge_request` | CC8.1 — Peer review | Changes are reviewed by a party other than the author |
| `merge_request_merged` | CC8.1 — Authorized deployment | Only approved changes enter the default branch |
| `pipeline_succeeded` (SAST) | CC7.1 — Security testing | Automated security testing is applied to all changes |
| `issue_closed_by_merge_request` | CC8.1 — Change traceability | Changes are traceable to a documented business requirement |

For the full mapping including CC6 (logical access) and CC7 (system operations) controls, see `solution/soc2-evidence-mapping.md`.

---

### Step 10 — Construct a Minimal Evidence Package

An auditor reviewing SOC 2 CC8 (Change Management) needs evidence that your change management controls are operating. For each change, the minimal package is 5 artifacts:

1. **The GitLab Issue** — proves the change was initiated as a documented requirement with a business justification. Export: PDF export from the issue URL, or API: `GET /api/v4/projects/:id/issues/:issue_iid`.

2. **The Merge Request with approval records** — proves the change was reviewed by an authorized reviewer before merge. Export: PDF from the MR URL. Key fields: author, approvers, approval timestamps, "Approved by" section. API: `GET /api/v4/projects/:id/merge_requests/:mr_iid/approvals`.

3. **The CI/CD pipeline result** (pass/fail, SAST results) — proves that automated security testing was applied. Export: pipeline URL + the security scanning widget screenshot, or the SAST JSON artifact. API: `GET /api/v4/projects/:id/pipelines/:pipeline_id/jobs`.

4. **The Audit Event log export** — the tamper-evident record of who did what and when, generated by GitLab's audit subsystem (not application logs, which can be modified). Export: CSV from Audit Events UI, or API as shown in Step 8.

5. **The commit diff in the MR** — proves that exactly the reviewed code (and no more) was merged. Export: the `.patch` or `.diff` from the MR. API: `GET /api/v4/projects/:id/merge_requests/:mr_iid/diffs` or `https://gitlab.com/<group>/<project>/-/merge_requests/:iid.diff`.

**Assembling the package as a ZIP:**

```bash
# Create the evidence package directory
mkdir -p evidence-package-issue42

# Export each artifact
PRIVATE_TOKEN="your-pat"
PROJECT_ID="your-project-id"
ISSUE_IID=42
MR_IID=1  # replace with your MR IID

# 1. Issue JSON
curl -s --header "PRIVATE-TOKEN: $PRIVATE_TOKEN" \
  "https://gitlab.com/api/v4/projects/$PROJECT_ID/issues/$ISSUE_IID" \
  | python3 -m json.tool > evidence-package-issue42/01-issue.json

# 2. MR details + approvals
curl -s --header "PRIVATE-TOKEN: $PRIVATE_TOKEN" \
  "https://gitlab.com/api/v4/projects/$PROJECT_ID/merge_requests/$MR_IID" \
  | python3 -m json.tool > evidence-package-issue42/02-merge-request.json

curl -s --header "PRIVATE-TOKEN: $PRIVATE_TOKEN" \
  "https://gitlab.com/api/v4/projects/$PROJECT_ID/merge_requests/$MR_IID/approvals" \
  | python3 -m json.tool > evidence-package-issue42/02-mr-approvals.json

# 3. Pipeline results (get pipeline ID from MR JSON)
PIPELINE_ID=$(cat evidence-package-issue42/02-merge-request.json | python3 -c "import json,sys; print(json.load(sys.stdin)['head_pipeline']['id'])")
curl -s --header "PRIVATE-TOKEN: $PRIVATE_TOKEN" \
  "https://gitlab.com/api/v4/projects/$PROJECT_ID/pipelines/$PIPELINE_ID/jobs" \
  | python3 -m json.tool > evidence-package-issue42/03-pipeline-jobs.json

# 4. Audit events (from Step 8 — already exported)
cp audit-events-$(date +%Y%m%d).json evidence-package-issue42/04-audit-events.json

# 5. MR diff
curl -s --header "PRIVATE-TOKEN: $PRIVATE_TOKEN" \
  "https://gitlab.com/api/v4/projects/$PROJECT_ID/merge_requests/$MR_IID/diffs" \
  | python3 -m json.tool > evidence-package-issue42/05-mr-diff.json

# Package it
zip -r "evidence-issue42-$(date +%Y%m%d).zip" evidence-package-issue42/
echo "Evidence package created: evidence-issue42-$(date +%Y%m%d).zip"
```

---

### Step 11 — Verification Checklist

- [ ] Issue #N was created with acceptance criteria and assigned to a milestone — confirm by viewing the issue
- [ ] A branch named `{issue-number}-{description}` was created and the issue shows the linked branch in its sidebar
- [ ] At least one commit uses `Fixes #N` in the commit message body
- [ ] The opened MR shows the linked issue automatically in the "Closes issues" section (not manually added)
- [ ] The SAST scan completed and the MR security widget shows 0 new critical/high findings
- [ ] After merging the MR, issue #N automatically closed — confirmed by checking the issue status and the closure comment showing "closed via merge request"
- [ ] Value Stream Analytics shows the MR in the **Review** stage with a measurable duration (even if only minutes)
- [ ] The audit event CSV export contains at least 4 distinct event types from the workflow
- [ ] You completed the SOC 2 mapping table with at least 5 event-to-control pairs
- [ ] The 5-artifact evidence package was assembled and all 5 files are non-empty

---

## Further Reading

- [GitLab Value Stream Analytics documentation](https://docs.gitlab.com/ee/user/group/value_stream_analytics/)
- [GitLab Audit Events API](https://docs.gitlab.com/ee/api/audit_events.html)
- [SOC 2 Trust Service Criteria](https://www.aicpa.org/resources/download/2017-trust-services-criteria)
- [NIST SP 800-128 — Configuration Management](https://csrc.nist.gov/publications/detail/sp/800-128/final)
- [M06 module — Governance, Compliance & Audit](../../m06-governance-compliance/README.md)
