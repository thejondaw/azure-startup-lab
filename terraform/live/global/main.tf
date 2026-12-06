# Global layer: CI identity, RBAC, logs, alerts, budget, policy. NEVER destroyed, ~$0
# Applied ONLY by make bootstrap (Owner) - CI can't change its own permissions

locals {
  subscription_scope = "/subscriptions/${var.subscription_id}"

  vault_reader_role = "4633458b-17de-408a-b874-0445c86b69e6" # Key Vault Secrets User

  tags = { project = "azure-startup-lab", managed-by = "terraform" }
}

data "azurerm_client_config" "current" {}

resource "azurerm_resource_group" "global" {
  name     = "rg-startup-global"
  location = var.location
  tags     = merge(local.tags, { layer = "global" })
}

# Empty RG persists - CI rights scoped to it, NOT to subscription
resource "azurerm_resource_group" "prod" {
  name     = "rg-startup-prod"
  location = var.location
  tags     = merge(local.tags, { layer = "prod", environment = "prod" })
}

# CI identity: GitHub OIDC -> managed identity. NO client secret, NO app registration

resource "azurerm_user_assigned_identity" "github" {
  name                = "id-startup-github"
  location            = var.location
  resource_group_name = azurerm_resource_group.global.name
}

# prod - approval in GitHub Environment. nightly - scheduled destroy, NO approval
resource "azurerm_federated_identity_credential" "github" {
  for_each = toset(["prod", "nightly"])

  name                      = "github-${each.key}"
  user_assigned_identity_id = azurerm_user_assigned_identity.github.id
  issuer                    = "https://token.actions.githubusercontent.com"
  audience                  = ["api://AzureADTokenExchange"]
  subject                   = "${var.github_oidc_subject_prefix}:environment:${each.key}"
}

resource "azurerm_role_assignment" "github" {
  for_each = {
    prod_contributor = { scope = azurerm_resource_group.prod.id, role = "Contributor" }
    prod_secrets     = { scope = azurerm_resource_group.prod.id, role = "Key Vault Secrets Officer" } # Writes DB password
    global_reader    = { scope = azurerm_resource_group.global.id, role = "Reader" }
    logs             = { scope = azurerm_log_analytics_workspace.main.id, role = "Log Analytics Contributor" } # Diagnostic settings
    state            = { scope = "${var.state_storage_account_id}/blobServices/default/containers/tfstate", role = "Storage Blob Data Contributor" }
  }

  scope                = each.value.scope
  role_definition_name = each.value.role
  principal_id         = azurerm_user_assigned_identity.github.principal_id
  principal_type       = "ServicePrincipal"
}

# CI may grant ONLY "Key Vault Secrets User" (VM identity) - can't escalate itself
resource "azurerm_role_assignment" "github_rbac" {
  scope                = azurerm_resource_group.prod.id
  role_definition_name = "Role Based Access Control Administrator"
  principal_id         = azurerm_user_assigned_identity.github.principal_id
  principal_type       = "ServicePrincipal"
  condition_version    = "2.0"
  condition            = <<-EOT
    (
      (!(ActionMatches{'Microsoft.Authorization/roleAssignments/write'}))
      OR
      (@Request[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAnyValues:GuidEquals {${local.vault_reader_role}})
    )
    AND
    (
      (!(ActionMatches{'Microsoft.Authorization/roleAssignments/delete'}))
      OR
      (@Resource[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAnyValues:GuidEquals {${local.vault_reader_role}})
    )
  EOT
}

# Logs survive nightly destroy - audit trail stays

resource "azurerm_log_analytics_workspace" "main" {
  name                = "log-startup"
  location            = var.location
  resource_group_name = azurerm_resource_group.global.name
  sku                 = "PerGB2018"
  retention_in_days   = 30   # Free up to 31
  daily_quota_gb      = 0.16 # ~5 GB/month free allowance
}

resource "azurerm_monitor_diagnostic_setting" "activity_log" {
  name                       = "activity-log"
  target_resource_id         = local.subscription_scope
  log_analytics_workspace_id = azurerm_log_analytics_workspace.main.id

  # Administrative = who ran run-command, changed RBAC, deleted what
  dynamic "enabled_log" {
    for_each = ["Administrative", "Security", "Policy", "Alert", "ServiceHealth"]
    content {
      category = enabled_log.value
    }
  }
}

resource "azurerm_monitor_action_group" "alerts" {
  name                = "ag-startup-alerts"
  resource_group_name = azurerm_resource_group.global.name
  short_name          = "startup"

  dynamic "email_receiver" {
    for_each = var.alert_email == "" ? [] : [var.alert_email]
    content {
      name                    = "email"
      email_address           = email_receiver.value
      use_common_alert_schema = true
    }
  }
}

resource "azurerm_consumption_budget_subscription" "monthly" {
  name            = "budget-startup"
  subscription_id = local.subscription_scope
  amount          = var.monthly_budget
  time_grain      = "Monthly"

  time_period {
    start_date = formatdate("YYYY-MM-01'T'00:00:00Z", timestamp())
  }

  dynamic "notification" {
    for_each = {
      actual_50      = { threshold = 50, type = "Actual" }
      actual_100     = { threshold = 100, type = "Actual" }
      forecasted_100 = { threshold = 100, type = "Forecasted" }
    }
    content {
      operator       = "GreaterThanOrEqualTo"
      threshold      = notification.value.threshold
      threshold_type = notification.value.type
      contact_groups = [azurerm_monitor_action_group.alerts.id]
    }
  }

  lifecycle {
    ignore_changes = [time_period] # Start date fixed at creation
  }
}

# Defender for Cloud: Foundational CSPM is free & ON by default - only contact here
resource "azurerm_security_center_contact" "main" {
  count = var.alert_email == "" ? 0 : 1

  name                = "default"
  email               = var.alert_email
  alert_notifications = true
  alerts_to_admins    = true
}

# Azure Policy - guardrails, NOT documentation

data "azurerm_policy_definition" "allowed_locations" {
  display_name = "Allowed locations"
}

data "azurerm_policy_definition" "allowed_vm_sizes" {
  display_name = "Allowed virtual machine size SKUs"
}

data "azurerm_policy_set_definition" "compliance" {
  display_name = var.compliance_initiative
}

resource "azurerm_subscription_policy_assignment" "allowed_locations" {
  name                 = "allowed-locations"
  display_name         = "Allowed locations"
  subscription_id      = local.subscription_scope
  policy_definition_id = data.azurerm_policy_definition.allowed_locations.id
  parameters           = jsonencode({ listOfAllowedLocations = { value = distinct([var.location, var.monitoring_location]) } })

  non_compliance_message {
    content = "Only ${var.location} (+ ${var.monitoring_location} for Application Insights) is allowed."
  }
}

resource "azurerm_resource_group_policy_assignment" "allowed_vm_sizes" {
  name                 = "allowed-vm-sizes"
  display_name         = "Allowed VM sizes (cost guard)"
  resource_group_id    = azurerm_resource_group.prod.id
  policy_definition_id = data.azurerm_policy_definition.allowed_vm_sizes.id
  parameters           = jsonencode({ listOfAllowedSKUs = { value = var.allowed_vm_sizes } })

  non_compliance_message {
    content = "VM size not allowed - 2 vCPU D-series ONLY (cost guard)."
  }
}

# Audit ONLY - shows in Defender -> Regulatory compliance
resource "azurerm_subscription_policy_assignment" "compliance" {
  name                 = "compliance-baseline"
  display_name         = var.compliance_initiative
  subscription_id      = local.subscription_scope
  policy_definition_id = data.azurerm_policy_set_definition.compliance.id
  enforce              = false
}
