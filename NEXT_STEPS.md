# Next Steps — Azure Provenance POC

## What's Been Done ✅

The complete Azure provenance system has been implemented locally with:

1. **Layer A** — Terraform provider `default_tags` for proactive resource tagging via TFE
2. **Layer B** — Event Grid tagger + Activity Log alerts for real-time detection across subscriptions
3. **Layer C** — Python report generator to scan and document all resources

All code is committed and ready to push to GitHub.

---

## How to Push to GitHub

### Option 1: From Your Machine (Recommended)

1. **Clone the repo locally:**
   ```bash
   git clone https://github.com/uperjob-a11y/azure_projects.git
   cd azure_projects
   ```

2. **Check what's there:**
   ```bash
   git log --oneline
   # Should show the three commits from this session
   ```

3. **Pull the latest (if anything changed):**
   ```bash
   git pull origin main
   ```

4. **Verify the structure:**
   ```bash
   ls -la
   # Should see: README.md, DEPLOYMENT.md, tfe-provenance-poc/, .gitignore, etc.
   ```

### Option 2: If You Have GitHub SSH Keys Set Up

```bash
cd /tmp/azure_projects
git push -u origin main
```

If prompted for credentials, provide your GitHub token (or use SSH keys if configured).

---

## After Pushing to GitHub

### 1. Review the Code

- [ ] Check all files rendered correctly on GitHub
- [ ] Verify no sensitive information (secrets, credentials) in the repo
- [ ] Read through the README and DEPLOYMENT guide

### 2. Set Up Terraform Enterprise Workspaces

Follow `DEPLOYMENT.md` to:
- [ ] Create `azure-provenance-poc-a` workspace (Layer A)
- [ ] Create `azure-provenance-poc-b` workspace (Layer B)
- [ ] Configure VCS connection to GitHub
- [ ] Set workspace variables and environment variables (ARM_*)

### 3. Deploy Layer A First

```bash
cd tfe-provenance-poc/part-a-provenance-tags/
# Edit terraform.tfvars.example → terraform.tfvars with your values
terraform plan
terraform apply
# Or trigger via TFE VCS push
```

**Verify:** Check tags on created resources in Azure portal.

### 4. Deploy Layer B Infrastructure

```bash
cd tfe-provenance-poc/part-b-realtime-detection/
# Edit terraform.tfvars.example → terraform.tfvars
terraform plan
terraform apply
```

**Then deploy Function code:**
```bash
cd event-grid-tagger/
func azure functionapp publish <function-app-name> --build remote
```

**Verify:** Create a resource manually, check for `provenance:managed_by=manual` tag within seconds.

### 5. Test Layer C

```bash
cd tfe-provenance-poc/part-c-documentation/
pip install -r requirements.txt
python3 generate_provenance_report.py
# Check provenance_report.md and .csv
```

---

## File Checklist

Verify all files are in your repo:

```
✅ README.md                          # Project overview
✅ DEPLOYMENT.md                      # Step-by-step guide
✅ PROJECT_SUMMARY.md                 # Detailed summary of what was built
✅ NEXT_STEPS.md                      # This file
✅ .gitignore                         # Excludes .terraform, *.tfvars, etc.

✅ tfe-provenance-poc/README.md       # Technical layer descriptions

✅ part-a-provenance-tags/
   ✅ provider.tf                     # default_tags with provenance metadata
   ✅ main.tf                         # Demo resources
   ✅ variables.tf                    # TFE-injected variables
   ✅ terraform.tf                    # TFE backend config
   ✅ terraform.tfvars.example        # Example config

✅ part-b-realtime-detection/
   ✅ main.tf                         # Event Grid, Function App, managed identity
   ✅ variables.tf                    # Infrastructure variables
   ✅ terraform.tf                    # TFE backend config
   ✅ terraform.tfvars.example        # Example config

   ✅ event-grid-tagger/
      ✅ function_app.tf              # Function App config
      ✅ src/function_app.py          # Python handler for tagging

   ✅ activity-log-alerts/
      ✅ alerts.tf                    # Activity Log Alert rules

✅ part-c-documentation/
   ✅ generate_provenance_report.py   # Report generator script
   ✅ requirements.txt                # Python dependencies
```

---

## Key Customizations You'll Need to Make

### 1. Terraform Enterprise Organization Name

In `part-a-provenance-tags/terraform.tf` and `part-b-realtime-detection/terraform.tf`:
```hcl
terraform {
  cloud {
    organization = "REPLACE_ORG"  # ← Replace with your org name
    workspaces { ... }
  }
}
```

### 2. Azure Credentials

Set these in TFE environment variables (for both workspaces):
```
ARM_SUBSCRIPTION_ID = your-subscription-id
ARM_CLIENT_ID = service-principal-client-id
ARM_CLIENT_SECRET = service-principal-secret (mark as sensitive!)
ARM_TENANT_ID = your-tenant-id
ARM_SKIP_PROVIDER_REGISTRATION = true
```

### 3. Git Repo Name

In TFE workspace variables (Layer A):
```
git_repo = your-org/azure_projects
```

### 4. Watched Subscriptions

In TFE workspace variables (Layer B):
```
watched_subscription_ids = ["sub-1", "sub-2", "sub-3"]
tfe_principal_name = "terraform-enterprise"  # Substring of your TFE service principal name
```

### 5. Storage Account Name (Layer B)

Must be globally unique and lowercase:
```
storage_account_name = "provtaggerstg12345"
```

### 6. Alerts (Layer B)

```
alert_email = your-email@company.com
alert_webhook_url = https://hooks.slack.com/services/...  # (optional)
```

---

## Troubleshooting Initial Deployment

### **Problem:** Terraform fails with "organization not found"
- **Solution:** Verify you edited `terraform.tf` with correct TFE org name

### **Problem:** ARM authentication fails
- **Solution:** Verify ARM_* environment variables are set correctly in TFE workspace

### **Problem:** Event Grid events not triggering Function
- **Solution:** Check Function App logs: `func azure functionapp logs tail --name <app-name>`

### **Problem:** Resources not getting tagged automatically
- **Solution:** Verify managed identity has Tag Contributor role on watched subscriptions

See **DEPLOYMENT.md** for more troubleshooting.

---

## Production Readiness Checklist

Before going to production:

- [ ] Replace demo resources in Layer A with your actual infrastructure
- [ ] Narrow Azure Function IAM role (currently Contributor → Tag Contributor)
- [ ] Store secrets (Slack webhook) in Azure Key Vault
- [ ] Enable diagnostic logging on Function App and Event Grid
- [ ] Test failover/recovery scenarios
- [ ] Document your custom tag additions
- [ ] Set up automated report scheduling (Daily/Weekly)
- [ ] Train platform team on using provenance tags
- [ ] Set SLO for resource tagging latency

---

## Questions or Enhancements?

### Extending Layer A (Provenance Tagging)
Edit `provider.tf` to add more tags as needed.

### Extending Layer B (Real-time Detection)
Edit `event-grid-tagger/src/function_app.py` to:
- Add more resource types for auto-tagging
- Customize alert messages
- Integrate with your ticketing system

### Extending Layer C (Reports)
Modify `generate_provenance_report.py` to:
- Add more columns/metrics
- Export to different formats (Excel, JSON, etc.)
- Integrate with dashboards/BI tools

---

## Support

For issues or questions:
1. Check **DEPLOYMENT.md** troubleshooting section
2. Review **PROJECT_SUMMARY.md** for architecture details
3. Open an issue in the GitHub repo
4. Contact your platform team

---

**Ready to deploy?** Start with `DEPLOYMENT.md` and follow step-by-step! 🚀
