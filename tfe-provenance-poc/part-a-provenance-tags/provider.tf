###############################################################################
# provider.tf — the heart of the proactive provenance capture for Azure.
#
# The `default_tags` block applies these tags to EVERY taggable resource
# this provider creates, with ZERO changes to individual resource blocks.
# The git commit and branch come straight from TFE's run environment, so
# every apply stamps the resource with the exact commit + repo that
# produced it — captured live at apply time, not hardcoded.
###############################################################################

terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.0"
    }
  }
}

provider "azurerm" {
  features {}

  subscription_id = var.subscription_id

  default_tags {
    labels = {
      # Provenance — the whole point of the POC
      "provenance:managed_by"     = "terraform-enterprise"
      "provenance:git_repo"       = var.git_repo
      "provenance:git_commit"     = var.TFC_CONFIGURATION_VERSION_GIT_COMMIT_SHA
      "provenance:git_branch"     = var.TFC_CONFIGURATION_VERSION_GIT_BRANCH
      "provenance:git_tag"        = var.TFC_CONFIGURATION_VERSION_GIT_TAG
      "provenance:tfe_run_id"     = var.TFC_RUN_ID
      "provenance:tfe_workspace"  = var.TFC_WORKSPACE_NAME
      "provenance:provisioned_at" = "tfe" # marker: NOT created by hand

      # Free-form ownership tags — adjust to taste
      "environment" = "poc"
      "owner"       = "platform"
    }
  }
}
