# GitLab Audit Event Export Guide

**Purpose:** Step-by-step instructions for exporting GitLab audit events via the UI and API, filtering by date range, user, and event type, and converting the output to a CSV evidence package.

**API version:** GitLab 17.x  
**Authentication:** Requires a Personal Access Token (PAT) with `read_audit_events` scope (or `api` scope).

---

## Part 1: Export via the GitLab UI

The UI export is the quickest method for ad-hoc audit evidence. It is suitable for exporting < 10,000 events.

### 1.1 Project-Level Audit Events

1. Navigate to: **Project > Security & Compliance > Audit Events**
2. Set the **Date range** filter using the calendar picker (start date and end date).
3. Optionally filter by **Author** (type a username to search).
4. Optionally filter by **Event** type using the dropdown.
5. Click **Export as CSV** — a CSV file will download asynchronously. GitLab will email you when the export is ready if it is large.

**CSV columns in the export:**

| Column | Description |
|--------|-------------|
| `ID` | Unique audit event identifier (monotonically increasing) |
| `Author ID` | Numeric user ID of the user who performed the action |
| `Author Name` | Display name at time of event |
| `Entity ID` | Numeric ID of the entity the action was performed on |
| `Entity Type` | Type: `Project`, `Group`, `User`, `MergeRequest`, etc. |
| `Entity Path` | Human-readable path of the entity |
| `Target ID` | ID of the target object (e.g., MR IID) |
| `Target Type` | Type of target |
| `Target Details` | Description of the target (e.g., MR title, branch name) |
| `Action` | What happened (e.g., "Merged", "Created", "Changed") |
| `IP Address` | IP of the user at the time of the action |
| `Created At (UTC)` | ISO 8601 timestamp |

### 1.2 Group-Level Audit Events

Group-level audit events include all project events within the group, plus group-level events (member changes, policy changes, etc.).

1. Navigate to: **Group > Security & Compliance > Audit Events**
2. The same filters and CSV export are available.

**Note:** Group-level export includes more events than project-level. For a comprehensive SOC 2 evidence package, use group-level export.

---

## Part 2: Export via the GitLab Audit Events API

The API provides more flexibility: pagination, filtering by event type, and integration into automated evidence collection scripts.

### 2.1 Authentication Setup

```bash
# Create a Personal Access Token with read_audit_events scope at:
# Profile > Access Tokens > Add new token
# Scope: read_audit_events (or 'api' for broader access)

PRIVATE_TOKEN="glpat-xxxxxxxxxxxxxxxxxxxx"
GITLAB_URL="https://gitlab.com"  # or your self-managed instance URL

# For a specific project:
PROJECT_ID="123456"  # Numeric ID from Project > Settings > General > Project ID

# For a group:
GROUP_ID="654321"    # Numeric ID from Group > Settings > General > Group ID
```

### 2.2 Fetch Audit Events with Date Range Filter

```bash
# Set date range for the audit period
PERIOD_START="2025-05-01T00:00:00Z"
PERIOD_END="2026-05-01T00:00:00Z"

# Fetch project audit events (paginated — default 20 per page, max 100)
curl --header "PRIVATE-TOKEN: $PRIVATE_TOKEN" \
  --url-query "created_after=$PERIOD_START" \
  --url-query "created_before=$PERIOD_END" \
  --url-query "per_page=100" \
  "$GITLAB_URL/api/v4/projects/$PROJECT_ID/audit_events" \
  | python3 -m json.tool > audit-events-page-1.json

# Check pagination headers for total page count
curl --head --header "PRIVATE-TOKEN: $PRIVATE_TOKEN" \
  --url-query "created_after=$PERIOD_START" \
  --url-query "created_before=$PERIOD_END" \
  --url-query "per_page=100" \
  "$GITLAB_URL/api/v4/projects/$PROJECT_ID/audit_events" \
  | grep -i x-total
```

### 2.3 Paginate Through All Events

```bash
#!/usr/bin/env bash
# fetch-all-audit-events.sh — Download all audit events for a project/group

PRIVATE_TOKEN="glpat-xxxxxxxxxxxxxxxxxxxx"
GITLAB_URL="https://gitlab.com"
PROJECT_ID="123456"
PERIOD_START="2025-05-01T00:00:00Z"
PERIOD_END="2026-05-01T00:00:00Z"
OUTPUT_FILE="audit-events-full.json"

PAGE=1
ALL_EVENTS="[]"

while true; do
    echo "Fetching page $PAGE..."
    RESPONSE=$(curl -s \
        --header "PRIVATE-TOKEN: $PRIVATE_TOKEN" \
        "$GITLAB_URL/api/v4/projects/$PROJECT_ID/audit_events?created_after=${PERIOD_START}&created_before=${PERIOD_END}&per_page=100&page=${PAGE}")

    # Count events on this page
    COUNT=$(echo "$RESPONSE" | python3 -c "import json,sys; print(len(json.load(sys.stdin)))")

    if [ "$COUNT" -eq 0 ]; then
        echo "No more events. Total pages fetched: $((PAGE - 1))"
        break
    fi

    # Append to accumulated events
    ALL_EVENTS=$(echo "[$ALL_EVENTS, $RESPONSE]" | python3 -c "
import json, sys
parts = json.load(sys.stdin)
flat = []
for part in parts:
    if isinstance(part, list):
        flat.extend(part)
print(json.dumps(flat))
")

    PAGE=$((PAGE + 1))
done

echo "$ALL_EVENTS" | python3 -m json.tool > "$OUTPUT_FILE"
echo "Saved $(echo "$ALL_EVENTS" | python3 -c "import json,sys; print(len(json.load(sys.stdin)))") events to $OUTPUT_FILE"
```

### 2.4 Filter by Event Type

The GitLab API supports filtering by `entity_type` but not directly by action string. Use Python post-processing:

```python
#!/usr/bin/env python3
# filter-audit-events.py — Filter audit events by event type and user

import json
import sys
import csv
from datetime import datetime

# Load all audit events
with open("audit-events-full.json") as f:
    events = json.load(f)

# Define the event types relevant for SOC 2 CC8 (Change Management)
CHANGE_MGMT_EVENTS = {
    "issue_created",
    "merge_request_created",
    "merge_request_merged",
    "merge_request_approved",
    "user_approved_merge_request",
    "issue_closed_by_merge_request",
    "protected_branch_push_rejected",
    "push_commit",
}

# Filter events
filtered = []
for event in events:
    action = str(event.get("action", "")).lower()
    entity_type = str(event.get("entity_type", "")).lower()
    details = event.get("details", {})

    # Match by action keyword or details content
    event_matches = any(
        keyword in action or keyword in str(details).lower()
        for keyword in CHANGE_MGMT_EVENTS
    )

    if event_matches:
        filtered.append(event)

print(f"Total events: {len(events)}")
print(f"Filtered events (CC8 change management): {len(filtered)}")

# Write to CSV
output_csv = "audit-events-cc8.csv"
if filtered:
    fieldnames = ["id", "created_at", "author_id", "author_name",
                  "entity_type", "entity_path", "action", "ip_address", "details_summary"]

    with open(output_csv, "w", newline="") as csvfile:
        writer = csv.DictWriter(csvfile, fieldnames=fieldnames)
        writer.writeheader()
        for event in filtered:
            details = event.get("details", {})
            writer.writerow({
                "id": event.get("id"),
                "created_at": event.get("created_at"),
                "author_id": event.get("author_id"),
                "author_name": event.get("author_name"),
                "entity_type": event.get("entity_type"),
                "entity_path": details.get("target_details") or event.get("entity_path"),
                "action": event.get("action"),
                "ip_address": event.get("ip_address"),
                "details_summary": str(details)[:200],
            })

    print(f"CSV written to: {output_csv}")
```

---

## Part 3: Filtering for Specific Workflow Evidence

### 3.1 Filter for a Specific Issue's Lifecycle

```python
#!/usr/bin/env python3
# trace-issue-lifecycle.py — Extract all events related to a specific issue

import json

ISSUE_IID = 42  # Replace with your issue number

with open("audit-events-full.json") as f:
    events = json.load(f)

issue_events = []
for event in events:
    details = event.get("details", {})
    # Match events that mention the issue IID
    if (
        str(ISSUE_IID) in str(details) or
        str(ISSUE_IID) in str(event.get("entity_path", "")) or
        event.get("target_type") == "Issue" and event.get("target_id") == ISSUE_IID
    ):
        issue_events.append({
            "id": event["id"],
            "timestamp": event["created_at"],
            "actor": event.get("author_name"),
            "action": event.get("action"),
            "details": event.get("details"),
        })

# Sort by timestamp
issue_events.sort(key=lambda e: e["timestamp"])

print(f"Audit trail for Issue #{ISSUE_IID}:")
print("=" * 80)
for event in issue_events:
    print(f"[{event['timestamp']}] {event['actor']}: {event['action']}")
    if event['details']:
        for key, val in event['details'].items():
            print(f"    {key}: {val}")
    print()
```

### 3.2 Sample `curl` Commands for Common Evidence Requests

```bash
# Get all merge request events (created, merged, approved) for the last 90 days
NINETY_DAYS_AGO=$(python3 -c "from datetime import datetime, timedelta; print((datetime.utcnow() - timedelta(days=90)).strftime('%Y-%m-%dT%H:%M:%SZ'))")

curl --header "PRIVATE-TOKEN: $PRIVATE_TOKEN" \
  "$GITLAB_URL/api/v4/projects/$PROJECT_ID/audit_events?created_after=${NINETY_DAYS_AGO}&per_page=100" \
  | python3 -c "
import json, sys
events = json.load(sys.stdin)
mr_events = [e for e in events if 'merge_request' in str(e.get('entity_type', '')).lower()
             or 'MergeRequest' in str(e.get('entity_type', ''))]
print(json.dumps(mr_events, indent=2))
"

# Get all user membership change events for a group
curl --header "PRIVATE-TOKEN: $PRIVATE_TOKEN" \
  "$GITLAB_URL/api/v4/groups/$GROUP_ID/audit_events?entity_type=GroupMember&per_page=100" \
  | python3 -m json.tool

# Get all protected branch modification events
curl --header "PRIVATE-TOKEN: $PRIVATE_TOKEN" \
  "$GITLAB_URL/api/v4/projects/$PROJECT_ID/audit_events?per_page=100" \
  | python3 -c "
import json, sys
events = json.load(sys.stdin)
branch_events = [e for e in events if 'branch' in str(e.get('details', {})).lower()]
print(json.dumps(branch_events, indent=2))
"
```

---

## Part 4: Producing the Evidence Package CSV

```python
#!/usr/bin/env python3
# produce-evidence-package.py — Generate a formatted CSV for auditor submission

import json
import csv
from datetime import datetime

# Configuration
AUDIT_PERIOD_START = "2025-05-01"
AUDIT_PERIOD_END = "2026-05-01"
CONTROL = "CC8 - Change Management"
PREPARED_BY = "Platform Engineering Team"
PREPARED_DATE = datetime.utcnow().strftime("%Y-%m-%d")

# Load filtered events (from filter-audit-events.py output)
with open("audit-events-cc8.csv") as f:
    reader = csv.DictReader(f)
    events = list(reader)

# Write formatted evidence package
output = f"evidence-{CONTROL.replace(' ', '-').replace('/', '-')}-{PREPARED_DATE}.csv"

with open(output, "w", newline="") as f:
    # Write header metadata
    f.write(f"# SOC 2 Evidence Package\n")
    f.write(f"# Control: {CONTROL}\n")
    f.write(f"# Audit Period: {AUDIT_PERIOD_START} to {AUDIT_PERIOD_END}\n")
    f.write(f"# Prepared by: {PREPARED_BY}\n")
    f.write(f"# Prepared on: {PREPARED_DATE}\n")
    f.write(f"# Total events in this export: {len(events)}\n")
    f.write(f"# Source: GitLab Audit Events API\n")
    f.write(f"# Chain of custody: Events exported from immutable audit log. ")
    f.write(f"GitLab audit events cannot be modified or deleted by administrators.\n")
    f.write("\n")

    # Write event data
    writer = csv.DictWriter(f, fieldnames=events[0].keys() if events else [])
    writer.writeheader()
    writer.writerows(events)

print(f"Evidence package written to: {output}")
print(f"Total events: {len(events)}")
print("\nProvide this file to the auditor along with:")
print("  1. This script (to demonstrate reproducibility)")
print("  2. The full unfiltered audit event export (to show no cherry-picking)")
print("  3. A signed statement confirming the data was exported from production GitLab")
```

---

## Part 5: Audit Event Streaming to External SIEM

For long-term retention beyond GitLab's 12-month UI limit, configure audit event streaming:

1. Navigate to **Group > Settings > Audit Event Streaming** (Ultimate feature).
2. Click **Add streaming destination**.
3. Enter your SIEM webhook URL (Splunk, Elastic, Datadog, etc.).
4. GitLab will send each audit event as a JSON HTTP POST in near-real-time.
5. Configure your SIEM to store events in an immutable storage tier (AWS S3 with Object Lock, GCS with Object Versioning, etc.).

**Sample SIEM filter to route only security-relevant events:**

```
# Splunk SPL filter for GitLab audit events webhook
index=gitlab_audit
| search entity_type IN ("MergeRequest", "Issue", "User", "Group", "ProtectedBranch")
| eval is_change_mgmt = if(match(action, "(?i)merge|create|approve|push|deploy"), 1, 0)
| where is_change_mgmt = 1
```
