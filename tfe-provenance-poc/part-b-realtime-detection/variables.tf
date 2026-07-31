###############################################################################
# variables.tf — real-time detection infrastructure variables
###############################################################################

variable "hub_subscription_id" {
  description = "Subscription ID where Event Grid topic and Function App will be deployed (hub subscription)"
  type        = string
  sensitive   = true
}

variable "watched_subscription_ids" {
  description = "List of subscription IDs to monitor for resource creation events"
  type        = list(string)
  sensitive   = true
}

variable "resource_group_name" {
  description = "Resource group for Event Grid and Function App infrastructure"
  type        = string
}

variable "location" {
  description = "Azure region for Event Grid and Function App"
  type        = string
  default     = "eastus"
}

variable "tfe_principal_name" {
  description = "Name substring of the TFE service principal (used to distinguish TFE from manual resource creation)"
  type        = string
  default     = "terraform-enterprise"
}

variable "alert_email" {
  description = "Email address for Activity Log Alert notifications"
  type        = string
  default     = ""
}

variable "alert_webhook_url" {
  description = "Optional webhook URL for Event Grid notifications (e.g., Slack incoming webhook)"
  type        = string
  default     = ""
  sensitive   = true
}

variable "alert_only_on_manual" {
  description = "If true, only alert when manual (non-TFE) resources are detected; if false, alert on all creations"
  type        = bool
  default     = true
}

variable "function_app_name" {
  description = "Name of the Azure Function App for provenance tagging"
  type        = string
  default     = "provenance-tagger"
}

variable "storage_account_name" {
  description = "Name of the storage account for Function App (must be globally unique)"
  type        = string
}

variable "event_grid_topic_name" {
  description = "Name of the Event Grid topic"
  type        = string
  default     = "provenance-events"
}

variable "environment" {
  description = "Environment name (e.g., poc, staging, prod)"
  type        = string
  default     = "poc"
}
