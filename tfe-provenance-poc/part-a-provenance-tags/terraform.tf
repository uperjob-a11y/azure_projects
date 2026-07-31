###############################################################################
# terraform.tf — TFE backend configuration
#
# Replace REPLACE_ORG with your actual TFE organization name.
# Configure the workspace in TFE to be VCS-driven (connected to GitHub).
###############################################################################

terraform {
  cloud {
    organization = "REPLACE_ORG"

    workspaces {
      name = "azure-provenance-poc-a"
    }
  }
}
