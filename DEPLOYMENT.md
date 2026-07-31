# Azure Provenance POC — Deployment Guide

This guide walks you through deploying the three-layer provenance system in Azure with Terraform Enterprise.

## Prerequisites

- **Azure Subscription(s)** — at least one hub subscription, plus the subscriptions to monitor
- **Terraform Enterprise** — configured with GitHub integration
- **Azure CLI** — `az login` to set up credentials
- **Service Principal** — with permissions to create resources and read Azure Activity Log
- **Python 3.9+** — for the report generation script

## Architecture Overview

```
┌─────────────────────────────────────────────────────────────┐
│                      Terraform Enterprise (GitHub)          │
│                                                              │
│  Layer A: Provider default_tags inject provenance metadata  │
└────────────────────────────┬────────────────────────────────┘
                             │ (apply)
                             ▼
┌──────────────────────────────────────────────────────────────┐
│                   Azure Resources                            │
│    (tagged with git_commit, git_repo, managed_by, etc)       │
└──────────────────────────────────────────────────────────────┘
                             ▲
        ┌────────────────────┴────────────────────┐
        │                                         │
        │ (Activity Log events)                  │
        │                                        │
┌───────┴──────────┐                   ┌────────┴────────┐
│                  │                   │                 │
│  Event Grid      │                   │ Activity Log    │
│  Tagger          │                   │ Alerts          │
│  (Layer B)       │                   │ (Layer B)       │
│                  │                   │                 │
│  - Auto-tags     │                   │ - Email         │
│  - Webhook       │                   │ - Webhooks      │
│    alerts        │                   │                 │
└───────┬──────────┘                   └────────┬────────┘
        │                                       │
        └───────────────────┬───────────────────┘
                            │
                            ▼
        ┌──────────────────────────────────────┐
        │  Layer C: Report Generation Script   │
        │  (provenance_report.md/csv)          │
        └──────────────────────────────────────┘
```

---

## Step 1: Set Up Terraform Enterprise Workspace

### For Layer A (Proactive Tagging)

1. **Create a TFE workspace** named `azure-provenance-poc-a`:
   ```
   Organization: your-org
   Workspace: azure-provenance-poc-a
   VCS: Connected to your GitHub repo
   ```

2. **Create workspace variables** in TFE:
   - `git_repo` = `your-org/azure_projects` (or your repo name)
   - `subscription_id` = your Azure subscription ID
   - `resource_group_name` = name of resource group for demo resources
   - `location` = `eastus` (or your preferred region)

3. **Create environment variables** in TFE (credentials):
   ```
   ARM_SUBSCRIPTION_ID = your-subscription-id
   ARM_CLIENT_ID = service-principal-client-id
   ARM_CLIENT_SECRET = service-principal-client-secret (marked as sensitive)
   ARM_TENANT_ID = your-tenant-id
   ARM_SKIP_PROVIDER_REGISTRATION = true
   ```

4. **Deploy Layer A:**
   ```bash
   cd tfe-provenance-poc/part-a-provenance-tags/
   # Edit terraform.tf to replace REPLACE_ORG with your TFE org
   git push origin main
   # Trigger a TFE run from the VCS
   ```

5. **Verify:**
   - In Azure portal, check tags on the created resources
   - `provenance:git_commit` should match your latest commit

---

## Step 2: Deploy Layer B (Real-time Detection)

### Setup Infrastructure (Event Grid + Function App)

1. **Create a hub subscription** (or use an existing one) where Event Grid and Function App will live.

2. **Create a second TFE workspace** `azure-provenance-poc-b`:
   ```
   Organization: your-org
   Workspace: azure-provenance-poc-b
   VCS: Connected to your GitHub repo
   ```

3. **Create workspace variables**:
   - `hub_subscription_id` = your hub subscription ID
   - `watched_subscription_ids` = `["sub-1", "sub-2", "sub-3"]` (subscriptions to monitor)
   - `resource_group_name` = name of resource group for infrastructure
   - `location` = `eastus`
   - `tfe_principal_name` = name substring of your TFE service principal (e.g., "terraform-enterprise")
   - `alert_email` = your email for alerts
   - `alert_webhook_url` = (optional) Slack webhook URL for webhook alerts
   - `storage_account_name` = globally unique name for Function storage (e.g., "provtagger12345")

4. **Set environment variables** (same as Layer A):
   ```
   ARM_SUBSCRIPTION_ID = hub-subscription-id
   ARM_CLIENT_ID, ARM_CLIENT_SECRET, ARM_TENANT_ID = same as before
   ```

5. **Deploy Layer B:**
   ```bash
   cd tfe-provenance-poc/part-b-realtime-detection/
   # Edit terraform.tf to replace REPLACE_ORG
   git push origin main
   # Trigger TFE run
   ```

6. **Grant Permissions:**
   - The Function App's managed identity needs **Tag Contributor** role on all watched subscriptions
   - This is configured automatically in the Terraform, but verify in Azure portal

7. **Deploy Function Code:**
   ```bash
   cd tfe-provenance-poc/part-b-realtime-detection/event-grid-tagger/
   
   # Option A: Using Azure CLI
   az functionapp deployment source config-zip \
     --resource-group <rg-name> \
     --name <function-app-name> \
     --src-file function.zip
   
   # Option B: Using Azure Functions Core Tools
   func azure functionapp publish <function-app-name> --build remote
   ```

8. **Test Layer B:**
   - Create a resource manually (e.g., a storage account) in one of the watched subscriptions
   - Within seconds, check:
     - ✅ Resource has `provenance:managed_by=manual` tag
     - ✅ Email alert received
     - ✅ (Optional) Slack webhook notification

---

## Step 3: Deploy Layer C (Documentation Report)

### Generate Provenance Report

1. **Install dependencies:**
   ```bash
   cd tfe-provenance-poc/part-c-documentation/
   pip install -r requirements.txt
   ```

2. **Run the report generator:**
   ```bash
   # Full inventory across all subscriptions in your tenant
   python3 generate_provenance_report.py
   
   # Only undocumented resources
   python3 generate_provenance_report.py --only-undocumented
   
   # Specific subscriptions
   python3 generate_provenance_report.py --subscriptions sub-1,sub-2,sub-3
   ```

3. **Output files:**
   - `provenance_report.md` — human-readable summary + tables
   - `provenance_report.csv` — structured data for import to dashboards/BI

4. **(Optional) Schedule reports:**
   - Create an Azure Automation runbook to run this script on a schedule (daily/weekly)
   - Or use an Azure Logic App with a scheduled trigger

---

## Troubleshooting

### Layer A Issues

**Problem:** Tags not appearing on resources after TFE apply
- **Check:** Verify `TFC_CONFIGURATION_VERSION_GIT_COMMIT_SHA` is in TFE workspace env vars
- **Check:** Confirm `git_repo` workspace variable is set
- **Check:** Ensure the provider has `default_tags` block

**Problem:** Terraform apply fails with "default_tags not supported"
- **Solution:** Update Azure provider to version ~> 3.0 or later in `terraform.tf`

### Layer B Issues

**Problem:** Events not triggering Function App
- **Check:** Verify Event Grid subscription is created and enabled
- **Check:** Confirm Function App is running and accessible
- **Check:** Check Function App logs: `func azure functionapp logs tail --name <app-name> --tail 20`

**Problem:** Alerts not sending
- **Check:** Verify Action Group is created in Azure portal
- **Check:** Confirm email address is correct and verified
- **Check:** For webhook, test the URL independently: `curl -X POST <webhook-url>`

**Problem:** Function can't tag resources
- **Solution:** Ensure managed identity has correct role assignments on watched subscriptions

### Layer C Issues

**Problem:** "No subscriptions found" when running report
- **Solution:** Ensure you're authenticated with `az login` or set `AZURE_SUBSCRIPTION_ID` env var

**Problem:** Script times out or runs slowly
- **Solution:** Use `--subscriptions` flag to narrow scope
- **Solution:** Check network connectivity to Azure

---

## Security Considerations (Before Production)

1. **Narrow Function App permissions** — Currently uses Contributor; restrict to only tagging permissions (create a custom role)
2. **Secure webhook URLs** — Store Slack webhook in Azure Key Vault, not in Terraform variables
3. **Audit Log retention** — Ensure Activity Log is retained for your compliance period
4. **RBAC for TFE** — Use least-privilege service principal for TFE, only what's needed for resources
5. **Storage account encryption** — Enable encryption at rest for the Function storage account
6. **Network isolation** — Consider using Private Endpoints for Event Grid and Function App

---

## Next Steps

1. **Customize resource tagging** — Edit `provider.tf` to add/remove custom tags
2. **Extend Function tagging** — Add more resource types to the `tag_resource()` function
3. **Integrate with ITSM** — Connect alerts to your ticketing system
4. **Monitor trend** — Schedule Layer C reports to track undocumented resource count trending toward zero
5. **Federate across tenants** — Adapt the setup to run across multiple Azure tenants if needed

---

## Support & Feedback

For issues or improvements, open a GitHub issue in the repository or contact the platform team.
