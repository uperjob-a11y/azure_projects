###############################################################################
# main.tf — demo resources proving the tagging works across resource types,
# INCLUDING IAM (service principals, role assignments).
#
# None of these blocks declare a `tags` argument. Every provenance tag is
# inherited from the provider's default_tags. Apply this through a TFE VCS run,
# then inspect the resources in the Azure portal — you'll see the real commit
# SHA + repo on each one.
###############################################################################

data "azurerm_client_config" "current" {}

# --- Storage account (taggable) -----------------------------------------------
resource "azurerm_storage_account" "provenance_demo" {
  name                     = "demostore${replace(data.azurerm_client_config.current.subscription_id, "-", "")}"
  resource_group_name      = var.resource_group_name
  location                 = var.location
  account_tier             = "Standard"
  account_replication_type = "GRS"

  lifecycle {
    ignore_changes = [tags]
  }
}

# --- App Service Plan (taggable) -----------------------------------------------
resource "azurerm_service_plan" "provenance_demo" {
  name                = "poc-provenance-demo-plan"
  resource_group_name = var.resource_group_name
  location            = var.location
  os_type             = "Linux"
  sku_name            = "B1"

  lifecycle {
    ignore_changes = [tags]
  }
}

# --- App Service (taggable) ---------------------------------------------------
resource "azurerm_linux_web_app" "provenance_demo" {
  name                = "poc-provenance-demo-app"
  resource_group_name = var.resource_group_name
  location            = var.location
  service_plan_id     = azurerm_service_plan.provenance_demo.id

  site_config {}

  lifecycle {
    ignore_changes = [tags]
  }
}

# --- Azure Service Principal (taggable) ----------------------------------------
# Service principals can be tagged, giving provenance visibility into identity.
resource "azuread_service_principal" "provenance_demo" {
  client_id = azuread_application.provenance_demo.client_id
}

resource "azuread_application" "provenance_demo" {
  display_name = "poc-provenance-demo-app"
}

# --- Role Assignment (documents who gets access) --------------------------------
# Note: role assignments themselves are NOT taggable in Azure, but the resource
# they grant access to (if it's a custom role) can be. This assignment documents
# provenance at the identity level.
resource "azurerm_role_assignment" "provenance_demo" {
  scope              = "/subscriptions/${var.subscription_id}/resourceGroups/${var.resource_group_name}"
  role_definition_id = azurerm_role_definition.provenance_demo.role_definition_resource_id
  principal_id       = azuread_service_principal.provenance_demo.id
}

# --- Custom Role Definition (taggable) -----------------------------------------
resource "azurerm_role_definition" "provenance_demo" {
  name       = "poc-provenance-demo-role"
  scope      = "/subscriptions/${var.subscription_id}"
  depends_on = [data.azurerm_client_config.current]

  permissions {
    actions     = ["Microsoft.Storage/storageAccounts/read"]
    not_actions = []
  }

  assignable_scopes = [
    "/subscriptions/${var.subscription_id}"
  ]
}

# --- Network Security Group (taggable) ----------------------------------------
resource "azurerm_network_security_group" "provenance_demo" {
  name                = "poc-provenance-demo-nsg"
  resource_group_name = var.resource_group_name
  location            = var.location

  lifecycle {
    ignore_changes = [tags]
  }
}

# --- Output -----------------------------------------------------------------------
output "demo_resource_provenance_tags_hint" {
  description = "Where to look to confirm provenance tags landed."
  value = join("\n", [
    "Storage Account: ${azurerm_storage_account.provenance_demo.name}",
    "App Service:     ${azurerm_linux_web_app.provenance_demo.name}",
    "Service Princ.:  ${azuread_service_principal.provenance_demo.display_name}",
    "Custom Role:     ${azurerm_role_definition.provenance_demo.name}",
    "Network Sec:     ${azurerm_network_security_group.provenance_demo.name}",
    "",
    "On each, the tag provenance:git_commit should equal the commit that triggered this TFE run.",
  ])
}
