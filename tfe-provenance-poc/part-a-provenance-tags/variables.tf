###############################################################################
# variables.tf — provenance tagging variables
###############################################################################

variable "subscription_id" {
  description = "Azure subscription ID where resources will be created"
  type        = string
  sensitive   = true
}

variable "resource_group_name" {
  description = "Name of the resource group"
  type        = string
}

variable "location" {
  description = "Azure region for resources"
  type        = string
  default     = "eastus"
}

variable "git_repo" {
  description = "GitHub repository (org/repo) that triggered this TFE run. Set as a Terraform variable in TFE workspace."
  type        = string
}

# TFE-injected environment variables — declare them as input vars so Terraform can read them
variable "TFC_CONFIGURATION_VERSION_GIT_COMMIT_SHA" {
  description = "Git commit SHA that triggered this TFE run (injected by TFE)"
  type        = string
  default     = "unknown"
}

variable "TFC_CONFIGURATION_VERSION_GIT_BRANCH" {
  description = "Git branch name (injected by TFE)"
  type        = string
  default     = "unknown"
}

variable "TFC_CONFIGURATION_VERSION_GIT_TAG" {
  description = "Git tag name, if any (injected by TFE)"
  type        = string
  default     = ""
}

variable "TFC_RUN_ID" {
  description = "Terraform Cloud run ID (injected by TFE)"
  type        = string
  default     = "unknown"
}

variable "TFC_WORKSPACE_NAME" {
  description = "TFE workspace name (injected by TFE)"
  type        = string
  default     = "unknown"
}

variable "TFC_WORKSPACE_SLUG" {
  description = "TFE workspace slug (injected by TFE)"
  type        = string
  default     = "unknown"
}
