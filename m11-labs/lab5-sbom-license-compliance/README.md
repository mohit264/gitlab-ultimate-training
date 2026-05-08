# Lab 5 — SBOM Generation & License Compliance Policy

**Module:** M05 — Security Suite (License Compliance extension)  
**Duration:** 60 minutes  
**Difficulty:** L3 Applied  
**Track:** Core Platform

---

## Learning Objectives

By the end of this lab you will be able to:

1. Configure a GitLab CI/CD pipeline to run Dependency Scanning and License Scanning.
2. Export a CycloneDX SBOM artifact from a pipeline and interpret its JSON structure.
3. Create a License Compliance policy that automatically blocks MRs with prohibited licences.
4. Understand how to document and manage licence exceptions via policy dismissals.
5. Map SBOM data to supply chain security concepts (purl, hashes, vulnerability correlation).

---

## Prerequisites

- GitLab Ultimate project (License Compliance policies require Ultimate)
- At least Maintainer role on the project
- Familiarity with YAML and Python `requirements.txt` format
- The pipeline must use a GitLab Runner with Docker executor (shared runners on GitLab.com satisfy this)

---

## Step-by-Step Instructions

### Step 1 — Add a Sample Application with Mixed Dependencies

You will work with the provided `solution/sample-requirements.txt`. This file contains a realistic mix of Python dependencies spanning multiple licence types, including one GPL-3.0 dependency that will trigger the policy you create.

1. In your training project, create a `src/` directory and add the following minimal Flask application. This gives the dependency scanners real code to analyse:

   ```python
   # src/app.py
   from flask import Flask
   import requests
   import pyotp

   app = Flask(__name__)

   @app.route("/health")
   def health():
       return {"status": "ok"}

   if __name__ == "__main__":
       app.run()
   ```

2. Copy `solution/sample-requirements.txt` to the root of your project as `requirements.txt`.

3. Review the file. Note the comments indicating licence type for each package. Identify which package will trigger a GPL policy violation.

4. Commit both files to a new branch: `lab5-sbom-compliance`.

   ```bash
   git checkout -b lab5-sbom-compliance
   git add src/app.py requirements.txt
   git commit -m "Add sample app with mixed dependency licences for SBOM lab"
   git push -u origin lab5-sbom-compliance
   ```

---

### Step 2 — Enable Dependency Scanning and License Scanning in the Pipeline

1. Copy `solution/.gitlab-ci.yml` to your project as `.gitlab-ci.yml`. Review the file before applying it — understand what each include template does.

2. Key sections to understand:
   - `include: template: Security/Dependency-Scanning.gitlab-ci.yml` — runs Gemnasium to scan `requirements.txt` and produce a vulnerability report
   - `include: template: Security/License-Scanning.gitlab-ci.yml` — runs the licence scanner to detect SPDX identifiers for each dependency
   - The `generate-sbom` job uses `cyclonedx-py` to produce a CycloneDX-format SBOM
   - `artifacts: reports: dependency_scanning:` and `license_scanning:` are the keys GitLab uses to parse the scan results into the Security Dashboard

3. Commit the pipeline file:

   ```bash
   git add .gitlab-ci.yml
   git commit -m "Add security scanning pipeline with SBOM generation"
   git push
   ```

---

### Step 3 — Run the Pipeline and View the Dependency List

1. Open a Merge Request from `lab5-sbom-compliance` into `main`.
2. Wait for the pipeline to complete. All three security jobs should pass (the policy violation you will create in Step 6 does not yet exist, so the pipeline will not be blocked).
3. In the MR, scroll to the **Security scanning** widget. You should see:
   - License Scanning results with a count of detected licences
   - Dependency Scanning results with any known CVEs in your dependencies
4. Navigate to **Project > Security & Compliance > License Compliance**.
5. Review the list of detected licences. Confirm you can see entries for:
   - MIT (from `flask`, `click`, `itsdangerous`, `certifi`, `urllib3`)
   - Apache-2.0 (from `requests`, `charset-normalizer`)
   - The GPL-3.0 licence from the deliberate dependency

6. Click on any dependency to see its full licence details and transitive dependencies.

---

### Step 4 — Export the CycloneDX SBOM Artifact

1. In the completed pipeline, navigate to the `generate-sbom` job.
2. In the **Artifacts** section on the right panel, click **Download** next to `sbom`.
3. Extract the downloaded archive. You will find a file named `sbom.json`.
4. Open the file in a text editor or VS Code. Proceed to Step 5 to interpret it.

   **Alternative (API download):**
   ```bash
   # Get the pipeline ID from the MR or pipeline list
   PIPELINE_ID=<your-pipeline-id>
   PROJECT_ID=<your-project-id>  # numeric ID from Project > Settings > General
   PRIVATE_TOKEN=<your-pat>

   # List artifacts for the generate-sbom job
   curl --header "PRIVATE-TOKEN: $PRIVATE_TOKEN" \
     "https://gitlab.com/api/v4/projects/$PROJECT_ID/pipelines/$PIPELINE_ID/jobs" \
     | python3 -m json.tool | grep -A5 '"name": "generate-sbom"'
   ```

---

### Step 5 — Read and Interpret the SBOM JSON

Open the `sbom.json` file. You are looking for specific fields. Use `solution/sbom-interpretation-guide.md` as a reference.

For each component in the `components` array, find and record:

| Field | What to Look For |
|-------|-----------------|
| `name` | The package name (e.g., `requests`) |
| `version` | The exact installed version |
| `purl` | Package URL — format: `pkg:pypi/requests@2.31.0` |
| `licenses[].license.id` | The SPDX identifier (e.g., `Apache-2.0`) |
| `hashes[].content` | The SHA-256 hash of the installed package |

**Exercise questions:**

1. What is the `purl` for the GPL-licensed dependency? Write it down — you will use this identifier when crafting the policy.
2. How many transitive dependencies does `flask` bring in?
3. Is the SBOM suitable for submission to a customer as a software component inventory? What information might be missing for a production application (hint: consider the `metadata.component` section)?

---

### Step 6 — Create a License Compliance Policy

1. Navigate to **Project > Security & Compliance > Policies**.
2. Click **New policy** > **License approval policy**.
3. Use the **YAML mode** (click "Edit as YAML") to paste the policy from `solution/license-approval-policy.yml`.
4. Review the policy YAML in the editor. Understand:
   - The `denied_licenses` list specifies SPDX identifiers that will automatically block MR merge
   - The `actions` section specifies who can approve an exception (at least 1 maintainer must approve)
5. Click **Configure policy** to save.

The policy will appear in the project's merge request approval rules as a system-managed rule. This rule cannot be overridden by individual developers — it is enforced by the policy engine.

---

### Step 7 — Re-Run the Pipeline and Verify the Policy Blocks the MR

1. On your `lab5-sbom-compliance` branch, make a trivial change (e.g., add a comment to `requirements.txt`) and push:

   ```bash
   echo "# Triggering policy check" >> requirements.txt
   git add requirements.txt
   git commit -m "Trigger pipeline to test policy enforcement"
   git push
   ```

2. Wait for the pipeline to complete.
3. In the MR approval widget, you should now see a **"License Compliance Policy"** approval rule that is blocking the merge.
4. The widget will show the specific licence that triggered the block (GPL-3.0 from the deliberate dependency).
5. Attempting to merge without satisfying this rule will result in an error even if all other approval rules are met.

---

### Step 8 — Dismiss the Violation with a Documented Exception

In some cases, a GPL-licensed dependency may be acceptable under specific use conditions (e.g., a developer tool used only during the build process, never shipped in the product). The dismissal workflow documents this decision.

1. Navigate to the **Security scanning** widget in the MR.
2. Click on the License Compliance finding for the GPL-3.0 violation.
3. Click **Dismiss** (or **Allow** depending on your GitLab version).
4. In the dismissal reason field, enter a detailed explanation. Example:

   ```
   Exception: GPLv3-licensed package is a build-time development tool only.
   It is installed in the CI environment but is not included in the
   production Docker image or shipped to end users. Legal review completed
   by [Legal Team] on 2026-05-08. Ticket reference: LEGAL-1247.
   This exception is valid until: 2027-05-01.
   Approved by: [Your Name], Lead Engineer.
   ```

5. Note that this dismissal is recorded as an audit event. Navigate to **Group > Security & Compliance > Audit Events** to find the dismissal record.

6. After dismissal, the MR can be merged (subject to other approval rules).

---

### Step 9 — Verification Checklist

- [ ] The pipeline includes both `dependency_scanning` and `license_scanning` report artifacts — confirm by inspecting the `generate-sbom` job artifacts in the pipeline UI
- [ ] The Security Dashboard shows at least 3 distinct licence types detected across your dependencies
- [ ] You exported the SBOM JSON and can identify the `purl` field for at least 5 components
- [ ] You created a License Compliance policy that lists GPL-3.0, AGPL-3.0, and LGPL-2.1 in the denied list
- [ ] After pushing the policy, the MR shows a blocking "License Compliance Policy" approval rule
- [ ] You dismissed the violation with a documented exception reason of at least 50 words
- [ ] The dismissal event is visible in the Audit Events log at the group level

---

## Clean-Up

1. After merging the MR, the licence policy will remain active on all future MRs. This is intentional — keep it for the duration of the training.
2. To remove the policy after the course: **Project > Security & Compliance > Policies** > select the policy > **Delete**.
3. Remove the deliberate GPL dependency from `requirements.txt` in a follow-up commit to leave the project in a clean state.

---

## Further Reading

- [CycloneDX Specification](https://cyclonedx.org/specification/overview/)
- [SPDX Licence List](https://spdx.org/licenses/)
- [GitLab License Compliance documentation](https://docs.gitlab.com/ee/user/compliance/license_approval_policies.html)
- [Package URL (purl) Specification](https://github.com/package-url/purl-spec)
- [NTIA SBOM Minimum Elements](https://www.ntia.gov/report/2021/minimum-elements-software-bill-materials-sbom)
