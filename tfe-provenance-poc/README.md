# POC — Real-time Azure Resource Provenance (Terraform Enterprise + GitHub)

**Goal:** for any resource in Azure across multiple subscriptions — infrastructure (VMs, storage, networking) **and** IAM (roles, policies, service principals) — know **which repo/commit produced it** and **whether it was created by hand**, capturing this as close to real time as possible, and produce a **documentation report** of resources across all subscriptions.

"Resource" here explicitly includes service principals, custom roles, and role assignments — not just infra.

The POC has three layers:

| Layer | What it does | When it acts |
|-------|--------------|--------------|
| **A — Proactive tagging** (`part-a-provenance-tags/`) | Stamps repo, commit, branch and TFE run onto EVERY resource (incl. IAM) via provider `default_tags`. | At TFE `apply` time. |
| **B — Reactive detection** (`part-b-realtime-detection/`) | Event Grid + Azure Function monitors every resource creation across subscriptions, tags out-of-band resources as `manual`, and alerts via Activity Log Alerts + Event Grid webhooks/email. | Seconds after the API call. |
| **C — Documentation report** (`part-c-documentation/`) | Scans all subscriptions in the tenant (taggable resources + IAM) and emits a Markdown + CSV report; flags undocumented/manual resources. | On demand / scheduled. |

Together they give full coverage: what goes through TFE self-documents; what does **not** (portal, CLI, API, another pipeline) is detected and marked on the fly; and Layer C turns the accumulated tags into an auditable inventory across your entire tenant.

---

## Layer A — Proactive tagging via TFE

### Key idea
Terraform Enterprise injects run-environment variables on every VCS-driven run.
If you declare a Terraform input variable with the **same name**, you can read
them in your config. The relevant ones:

- `TFC_CONFIGURATION_VERSION_GIT_COMMIT_SHA` — exact commit of the run
- `TFC_CONFIGURATION_VERSION_GIT_BRANCH` — branch
- `TFC_CONFIGURATION_VERSION_GIT_TAG` — tag (if any)
- `TFC_RUN_ID`, `TFC_WORKSPACE_NAME`, `TFC_WORKSPACE_SLUG`

These resolve **live** on each apply, so the `provenance:git_commit` tag always reflects
the commit that triggered the deploy — nothing is hardcoded.

### Coverage: all taggable resources
In Azure, **most resources accept tags**. Layer A applies provenance tags to every resource your Terraform creates, including:
- Compute (VMs, App Service, Functions, AKS, etc.)
- Storage (Blob, Queue, Table, File Share, etc.)
- Networking (VNets, NSGs, Load Balancers, etc.)
- Databases (SQL, Cosmos, PostgreSQL, etc.)
- Identity (service principals, custom roles, *some* IAM resources)

> **Limitation:** Some Azure resources don't support tags (e.g., some sub-resources, classic deployments). They won't be tagged; Layer B will still detect and alert on them.

### Setup
1. In `terraform.tf`, set your TFE `organization` + `hostname` and the workspace name (replace `REPLACE_ORG`).
2. Connect the workspace to your GitHub repo (VCS-driven) so TFE populates the `TFC_*` variables.
3. In the workspace, create a **Terraform variable** `git_repo` = `your-org/your-repo`.
4. In the workspace, create **Azure credentials** (ARM_SUBSCRIPTION_ID, ARM_CLIENT_ID, ARM_CLIENT_SECRET, ARM_TENANT_ID, ARM_SKIP_PROVIDER_REGISTRATION=true).
5. Run a plan/apply from a commit, then check the tags on a resource: `provenance:git_commit` must match the run's commit.
6. For **multiple subscriptions**, use separate TFE workspaces (one per subscription) or provider aliases in a single workspace.

---

## Layer B — Real-time detection (Event Grid + Activity Log Alerts)

### Why it's real time
Azure Activity Log captures **all control plane** changes across subscriptions.
Layer B uses two complementary mechanisms:

#### 1. Event Grid Tagger (auto-tag)
- Event Grid subscription on Activity Log events for Create/Write operations
- Triggers an Azure Function that:
  1. Reads `Caller` (Identity) from the Activity Log event → knows **who** created the resource.
  2. Checks if the caller is your TFE service principal / managed identity.
  3. If not TFE → tags the resource as `provenance:managed_by=manual`.
  4. Tags the resource with `provenance:created_by`, `provenance:created_at`, `provenance:detected_by`.
- Covers **all resource types** supported by Azure tagging API; extend the tagger as needed.

#### 2. Activity Log Alerts (notify)
- Built-in Activity Log Alert rules fire on resource creation/modification.
- Sends email or webhook alerts when manual resources are detected.
- Low overhead, works across subscriptions natively.

### Multi-subscription setup
Layer B works across all subscriptions in your tenant:
- **Event Grid Tagger:** Deploy one Event Grid topic + Function App in a "hub" subscription; subscribe from Activity Log in all subscriptions via event routing.
- **Activity Log Alerts:** Configure per-subscription or tenant-wide rules.

### Setup
1. Set your TFE service principal / managed identity name in `tfe_principal_name` variable.
2. Create the Event Grid topic and Function App in a central subscription (or per-subscription).
3. Subscribe all subscriptions' Activity Log to the Event Grid topic.
4. Deploy Activity Log Alert rules.
5. Test: create a resource by hand (e.g., a VM or storage account) in one subscription. Within seconds you should see:
   - `provenance:managed_by=manual` tag on the resource
   - Email/webhook alert notification

---

## Layer C — Documentation report

`part-c-documentation/generate_provenance_report.py` scans **all subscriptions in the tenant** and writes:

- `provenance_report.md` — summary + full inventory table + a highlighted list of **undocumented** resources (missing `provenance:managed_by` → likely manual or untagged).
- `provenance_report.csv` — same data for spreadsheets/BI.

It covers all taggable resources via the Azure Resource Graph query API and IAM entities (service principals, custom roles, role assignments) via the Graph API.

### Run it
```bash
pip install -r requirements.txt
# Full inventory across all subscriptions in the tenant:
python3 generate_provenance_report.py
# Only undocumented/manual resources:
python3 generate_provenance_report.py --only-undocumented
# Specific subscriptions (comma-separated):
python3 generate_provenance_report.py --subscriptions sub-1,sub-2,sub-3
```

Required permissions (on each subscription): `Microsoft.Resources/subscriptions/resourceGroups/read`, resource tagging read, and IAM read on service principals and role assignments. Run with a service principal or user account that has these permissions.

> Tip: schedule this as an Azure Automation runbook or Logic App to keep a living inventory and watch the "undocumented" count trend to zero.

---

## Suggested deployment order
1. **Layer B first** (the guard), so it's already watching for manual creations.
   - Deploy Event Grid topic + Function App.
   - Subscribe all subscriptions' Activity Log.
   - Deploy Activity Log Alerts.
2. **Layer A** next, for clean tagging of everything that flows through TFE.
   - Deploy Terraform workspaces with provenance tags.
3. **Layer C** on a schedule, to document and audit continuously.

## Known limitations (this is a POC)
- Event Grid Tagger covers most resource types; some Azure-specific resources may require custom tagger implementations.
- Non-taggable resources and sub-resources can't be tagged — they're alerted only.
- The guard's managed identity uses broad permissions; scope it down before production.
- Multi-subscription setup requires proper Event Grid routing; test in a non-prod tenant first.
- Some legacy or classic resources may not appear in Activity Log; they're not covered by this POC.
