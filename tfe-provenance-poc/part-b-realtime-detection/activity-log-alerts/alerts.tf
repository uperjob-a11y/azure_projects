###############################################################################
# activity-log-alerts/alerts.tf — Activity Log Alerts for provenance detection
#
# Complements Event Grid Tagger with direct alerts. Activity Log Alerts are
# simpler to set up and work natively across subscriptions without additional
# infrastructure.
###############################################################################

variable "alert_email" {
  description = "Email address for Activity Log Alert notifications"
  type        = string
}

variable "watched_subscription_ids" {
  description = "Subscription IDs to monitor"
  type        = list(string)
  sensitive   = true
}

variable "alert_only_on_manual" {
  description = "If true, only alert on manual creations"
  type        = bool
  default     = true
}

variable "environment" {
  description = "Environment name for alert naming"
  type        = string
  default     = "poc"
}

variable "location" {
  description = "Azure region"
  type        = string
  default     = "eastus"
}

# --- Action Group for Alert Notifications ------------------------------------
resource "azurerm_monitor_action_group" "provenance_alerts" {
  name                = "provenance-alerts-${var.environment}"
  resource_group_name = var.resource_group_name
  short_name          = "ProvAlerts"

  email_receiver {
    name                    = "provenance-admin"
    email_address           = var.alert_email
    use_common_alert_schema = true
  }
}

# --- Activity Log Alert for Resource Creation --------------------------------
# Fires when ANY resource is created (ResourceWriteSuccess)
resource "azurerm_monitor_activity_log_alert" "resource_creation" {
  for_each = toset(var.watched_subscription_ids)

  name                = "provenance-resource-creation-${substr(each.value, 0, 8)}"
  resource_group_name = var.resource_group_name
  scopes              = ["/subscriptions/${each.value}"]
  enabled             = true
  description         = "Alert on resource creation events for provenance tracking"

  criteria {
    category       = "Administrative"
    operation_name = "Microsoft.Resources/deployments/write"
    status         = "Succeeded"
  }

  action {
    action_group_id = azurerm_monitor_action_group.provenance_alerts.id
  }

  depends_on = [azurerm_monitor_action_group.provenance_alerts]
}

# --- Activity Log Alert for IAM Changes ----------------------------------------
# Fires when role assignments are created (identity provenance)
resource "azurerm_monitor_activity_log_alert" "iam_creation" {
  for_each = toset(var.watched_subscription_ids)

  name                = "provenance-iam-changes-${substr(each.value, 0, 8)}"
  resource_group_name = var.resource_group_name
  scopes              = ["/subscriptions/${each.value}"]
  enabled             = true
  description         = "Alert on IAM/role assignment creation for provenance tracking"

  criteria {
    category       = "Administrative"
    operation_name = "Microsoft.Authorization/roleAssignments/write"
    status         = "Succeeded"
  }

  action {
    action_group_id = azurerm_monitor_action_group.provenance_alerts.id
  }

  depends_on = [azurerm_monitor_action_group.provenance_alerts]
}

output "action_group_id" {
  description = "Monitor action group ID for alerts"
  value       = azurerm_monitor_action_group.provenance_alerts.id
}
