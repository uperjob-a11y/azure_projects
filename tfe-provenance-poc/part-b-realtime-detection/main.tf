###############################################################################
# main.tf — Event Grid topic and Function App for provenance tagging
###############################################################################

data "azurerm_client_config" "current" {}

# --- Storage Account for Function App State -----------------------------------
resource "azurerm_storage_account" "function_storage" {
  name                     = var.storage_account_name
  resource_group_name      = var.resource_group_name
  location                 = var.location
  account_tier             = "Standard"
  account_replication_type = "GRS"
}

# --- Event Grid System Topic for Activity Log ---------------------------------
# This system topic will be linked to Activity Log in subscribed subscriptions.
resource "azurerm_eventgrid_topic" "provenance" {
  name                = var.event_grid_topic_name
  resource_group_name = var.resource_group_name
  location            = var.location
}

# --- App Service Plan for Function App ----------------------------------------
resource "azurerm_service_plan" "function_plan" {
  name                = "provenance-tagger-plan"
  resource_group_name = var.resource_group_name
  location            = var.location
  os_type             = "Linux"
  sku_name            = "Y1"
}

# --- Function App (Consumption plan) ------------------------------------------
resource "azurerm_linux_function_app" "provenance_tagger" {
  name                       = var.function_app_name
  resource_group_name        = var.resource_group_name
  location                   = var.location
  service_plan_id            = azurerm_service_plan.function_plan.id
  storage_account_name       = azurerm_storage_account.function_storage.name
  storage_account_access_key = azurerm_storage_account.function_storage.primary_access_key

  site_config {
    application_stack {
      python_version = "3.11"
    }
  }

  app_settings = {
    "FUNCTIONS_WORKER_RUNTIME"       = "python"
    "AzureWebJobsFeatureFlags"        = "EnableWorkerIndexing"
    "TFE_PRINCIPAL_NAME"              = var.tfe_principal_name
    "ALERT_ONLY_ON_MANUAL"            = var.alert_only_on_manual ? "true" : "false"
    "ALERT_WEBHOOK_URL"               = var.alert_webhook_url != "" ? var.alert_webhook_url : ""
  }
}

# --- Managed Identity for Function App ----------------------------------------
resource "azurerm_user_assigned_identity" "function_identity" {
  name                = "provenance-tagger-identity"
  resource_group_name = var.resource_group_name
  location            = var.location
}

# --- Role Assignment: Function App can tag resources in subscriptions -----------
# This role assignment allows the Function to tag resources across all watched subscriptions
resource "azurerm_role_assignment" "function_tagger_role" {
  for_each            = toset(var.watched_subscription_ids)
  scope               = "/subscriptions/${each.value}"
  role_definition_id  = "/subscriptions/${each.value}/providers/Microsoft.Authorization/roleDefinitions/b24988ac-6180-42a0-ab88-20f7382dd24c" # Contributor role (simplify to Tag Contributor in prod)
  principal_id        = azurerm_user_assigned_identity.function_identity.principal_id
}

# --- Event Grid Subscription to Activity Log ----------------------------------
# Routes Activity Log events from all subscriptions to the Function App trigger
resource "azurerm_eventgrid_event_subscription" "activity_log" {
  for_each = toset(var.watched_subscription_ids)

  name              = "provenance-activity-log-${each.value}"
  scope             = "/subscriptions/${each.value}"
  event_delivery_schema = "CloudEventSchemaV1_0"

  webhook_endpoint {
    url = "${azurerm_linux_function_app.provenance_tagger.default_hostname}/runtime/webhooks/EventGrid?functionName=provenance_tagger&code=default"
  }

  storage_queue_endpoint {
    storage_account_id                  = azurerm_storage_account.function_storage.id
    resource_group_name                 = var.resource_group_name
  }

  included_event_types = [
    "Microsoft.Resources.ResourceWriteSuccess",
    "Microsoft.Authorization.RoleAssignmentsWriteSuccess"
  ]

  subject_filter {
    subject_begins_with = ""
  }

  depends_on = [azurerm_linux_function_app.provenance_tagger]
}

# --- Outputs -------------------------------------------------------------------
output "event_grid_topic_id" {
  description = "Event Grid topic ID for manual subscription setup"
  value       = azurerm_eventgrid_topic.provenance.id
}

output "function_app_id" {
  description = "Azure Function App ID"
  value       = azurerm_linux_function_app.provenance_tagger.id
}

output "function_identity_id" {
  description = "Managed Identity ID used by Function App"
  value       = azurerm_user_assigned_identity.function_identity.id
}
