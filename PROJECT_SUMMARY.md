# Azure Provenance POC — Project Summary

## ✅ What's Been Implemented

A complete three-layer resource provenance system for Azure, mirroring your AWS implementation but optimized for Azure's architecture and multi-subscription tenants.

---

## 📁 Project Structure

```
azure_projects/
├── README.md                                    # Project overview
├── DEPLOYMENT.md                                # Step-by-step deployment guide
├── PROJECT_SUMMARY.md                           # This file
├── .gitignore
│
└── tfe-provenance-poc/
    ├── README.md                                # Technical details for each layer
    │
    ├── part-a-provenance-tags/                 # LAYER A: Proactive tagging
    │   ├── provider.tf                          # default_tags with provenance metadata
    │   ├── main.tf                              # Demo resources (storage, app service, IAM, etc.)
    │   ├── variables.tf                         # TFE-injected variables (commit, branch, repo)
    │   ├── terraform.tf                         # TFE backend config
    │   └── terraform.tfvars.example             # Example config
    │
    ├── part-b-realtime-detection/               # LAYER B: Real-time detection
    │   ├── main.tf                              # Event Grid topic, Function App, managed identity
    │   ├── variables.tf                         # Infrastructure variables
    │   ├── terraform.tf                         # TFE backend config
    │   ├── terraform.tfvars.example             # Example config
    │   │
    │   ├── event-grid-tagger/                  # Event Grid-triggered Function
    │   │   ├── function_app.tf                 # Function App config
    │   │   └── src/
    │   │       └── function_app.py             # Python handler that tags resources
    │   │
    │   └── activity-log-alerts/                 # Activity Log Alert rules
    │       └── alerts.tf                        # Email/webhook alerts
    │
    └── part-c-documentation/                    # LAYER C: Report generation
        ├── generate_provenance_report.py        # Scan all subscriptions, generate reports
        └── requirements.txt                     # Python dependencies (azure-mgmt-*, requests)
```

---

## 🎯 Layer Overview

### **Layer A: Proactive Tagging** (`part-a-provenance-tags/`)

**What it does:**
- Terraform Enterprise injects run-environment variables on every VCS-driven apply
- Provider's `default_tags` stamps provenance metadata onto **every taggable resource**
- Tags are applied at apply time, automatically

**Tags applied:**
```
provenance:managed_by = "terraform-enterprise"
provenance:git_commit = <actual commit SHA>
provenance:git_branch = <branch name>
provenance:git_repo = <org/repo>
provenance:git_tag = <tag, if any>
provenance:tfe_run_id = <TFE run ID>
provenance:tfe_workspace = <workspace name>
provenance:provisioned_at = "tfe"
```

**Coverage:**
- ✅ Compute (VMs, App Service, Functions, AKS, etc.)
- ✅ Storage (Blob, Queue, Table, etc.)
- ✅ Networking (VNets, NSGs, Load Balancers, etc.)
- ✅ Databases (SQL, Cosmos, etc.)
- ✅ Identity (Service Principals, Custom Roles, etc.)

**Status:** Ready to deploy

---

### **Layer B: Real-time Detection** (`part-b-realtime-detection/`)

**What it does:**
- Monitors Azure Activity Log for resource creation/modification events across **all subscriptions**
- **Event Grid tagger:** Auto-tags resources, distinguishes TFE vs. manual creations
- **Activity Log alerts:** Sends email/webhook notifications for resource creation

**Dual approach:**
1. **Event Grid Tagger (automatic):**
   - Listens for `ResourceWriteSuccess` events across subscriptions
   - Triggers Azure Function that tags resources in seconds
   - Automatically tags manual resources as `provenance:managed_by=manual`

2. **Activity Log Alerts (notification):**
   - Simpler, no additional infrastructure
   - Direct email/webhook alerts to platform team
   - Works natively across subscriptions

**Tags applied (by tagger):**
```
provenance:managed_by = "terraform-enterprise" OR "manual"
provenance:created_by = <identity that created it>
provenance:created_at = <timestamp>
provenance:detected_by = "event-grid-tagger"
```

**Status:** Ready to deploy (requires Azure Function Core Tools for code deployment)

---

### **Layer C: Documentation Report** (`part-c-documentation/`)

**What it does:**
- Scans **all subscriptions in the tenant** for taggable resources and IAM entities
- Generates human-readable (Markdown) and machine-readable (CSV) reports
- Highlights undocumented resources (missing `provenance:managed_by` → likely manual)

**Output files:**
- `provenance_report.md` — summary + full inventory + undocumented backlog
- `provenance_report.csv` — structured data for dashboards/BI

**Usage:**
```bash
# Full inventory
python3 generate_provenance_report.py

# Only undocumented resources
python3 generate_provenance_report.py --only-undocumented

# Specific subscriptions
python3 generate_provenance_report.py --subscriptions sub-1,sub-2,sub-3
```

**Status:** Ready to use (schedule as Azure Automation runbook or Logic App for continuous monitoring)

---

## 🚀 Next Steps

### 1. **For You to Do (Before Deployment)**

- [ ] **Decide on hub subscription:** Which subscription will host Event Grid topic and Function App? (Layer B)
- [ ] **Gather subscription IDs:** List all subscriptions in the tenant that should be monitored (Layer B)
- [ ] **Create TFE organization/workspace:** Set up two workspaces (`azure-provenance-poc-a`, `azure-provenance-poc-b`)
- [ ] **Create service principal:** For Azure credentials in TFE (with permissions to create resources + read Activity Log)
- [ ] **Optional: Slack webhook:** If you want webhook alerts, get a Slack incoming webhook URL

### 2. **Deployment Sequence**

Follow `DEPLOYMENT.md` step-by-step:
1. Deploy **Layer A** first (proactive tagging)
2. Deploy **Layer B** infrastructure next (Event Grid, Function App, alerts)
3. Deploy **Layer C** report generator (on-demand or scheduled)

### 3. **Customization**

- **Tags:** Edit `provider.tf` (Layer A) to add/remove custom tags
- **Resource types:** Extend Python Function (Layer B) to tag more resource types
- **Notifications:** Configure Slack webhooks or email distribution lists (Layer B)
- **Report schedule:** Create Azure Automation/Logic App runbook to run Layer C daily

### 4. **Production Hardening**

- Narrow Azure Function IAM role from Contributor to custom role (Layer B)
- Store sensitive values (Slack webhook) in Azure Key Vault (Layer B)
- Enable Function App diagnostic logs (Layer B)
- Configure Activity Log retention policy (Layer B)

---

## 🔑 Key Differences from AWS Implementation

| Aspect | AWS | Azure |
|--------|-----|-------|
| **Real-time detection** | EventBridge (managed) | Event Grid (managed) |
| **Auto-tagging** | Lambda (Python) | Azure Function (Python) |
| **Alerts** | SNS + email | Activity Log Alerts + webhooks |
| **Multi-subscription** | Not native, custom routing | Built-in with Event Grid subscriptions |
| **IAM provenance** | CloudTrail (global in us-east-1) | Azure AD activities (Graph API) |
| **Report generation** | Boto3 + Resource Groups Tag API | Azure Resource Graph + Graph API |

---

## 📊 Tag Naming Convention

All provenance tags use the `provenance:` prefix for clarity:

```
provenance:managed_by        # Who created it (terraform-enterprise, manual)
provenance:git_commit        # Git commit SHA
provenance:git_branch        # Git branch name
provenance:git_repo          # GitHub repo (org/repo)
provenance:git_tag           # Git tag (if any)
provenance:tfe_run_id        # Terraform Enterprise run ID
provenance:tfe_workspace     # TFE workspace name
provenance:created_by        # Identity that created it (manual resources)
provenance:created_at        # Timestamp of creation
provenance:detected_by       # Detection mechanism (event-grid-tagger)
provenance:provisioned_at    # Marker: "tfe" = not manual
```

---

## 🔐 Security Considerations

### Before Production Deployment

1. **Function App IAM:** Currently Contributor; restrict to custom "Tag Contributor" role
2. **Webhook secrets:** Store Slack webhook URL in Azure Key Vault, not TF variables
3. **Storage encryption:** Enable encryption at rest for Function App storage account
4. **Network isolation:** Consider Private Endpoints for Event Grid/Function (if on VNet)
5. **Audit logging:** Enable diagnostic logs on Event Grid and Function App
6. **RBAC:** Ensure TFE service principal has minimal permissions (only what's needed for resources)

---

## 📝 Files Ready to Push to GitHub

All files have been created and committed locally. To push to GitHub:

```bash
cd /path/to/azure_projects
git push -u origin main
```

This will upload:
- All Terraform configurations (Layer A, B, C)
- Python Function code
- Report generation script
- Deployment guide and examples
- Documentation

---

## 🆘 Support & Troubleshooting

See `DEPLOYMENT.md` for:
- Common issues and fixes
- Security hardening steps
- Scaling to multiple tenants
- Integrating with ITSM platforms

---

## 📈 Success Metrics

Once deployed, track:
1. **Provenance coverage:** % of resources with `provenance:managed_by` tag → target 95%+
2. **Manual resource detection latency:** < 10 seconds from creation to tag
3. **Alert delivery latency:** < 5 seconds from resource creation to alert
4. **Report generation time:** < 30 minutes for 10k+ resources across 10+ subscriptions

---

**Ready to deploy?** Start with `DEPLOYMENT.md` and follow the step-by-step guide!
