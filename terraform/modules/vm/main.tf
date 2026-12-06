# App VM: Ubuntu 24.04, Docker Compose. NO public SSH, NO credentials on disk
# Identity -> Key Vault, Azure Monitor Agent -> Log Analytics, platform patching

locals {
  admin_username = "azureops"
  site_address   = azurerm_public_ip.main.fqdn
}

# Identity BEFORE VM - role ready at first boot (NO propagation race)
resource "azurerm_user_assigned_identity" "vm" {
  name                = "id-${var.name}-vm"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_role_assignment" "secrets" {
  scope                = var.key_vault_id
  role_definition_name = "Key Vault Secrets User" # Read ONLY
  principal_id         = azurerm_user_assigned_identity.vm.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_public_ip" "main" {
  name                = "pip-${var.name}"
  location            = var.location
  resource_group_name = var.resource_group_name
  allocation_method   = "Static"
  sku                 = "Standard"
  domain_name_label   = var.dns_label
  tags                = var.tags
}

resource "azurerm_network_interface" "main" {
  name                = "nic-${var.name}"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags

  ip_configuration {
    name                          = "primary"
    subnet_id                     = var.subnet_id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.main.id
  }
}

resource "azurerm_linux_virtual_machine" "main" {
  name                            = "vm-${var.name}"
  location                        = var.location
  resource_group_name             = var.resource_group_name
  size                            = var.size
  disk_controller_type            = "NVMe" # D v6/v7 - NO SCSI
  network_interface_ids           = [azurerm_network_interface.main.id]
  admin_username                  = local.admin_username
  disable_password_authentication = true
  encryption_at_host_enabled      = var.encryption_at_host
  secure_boot_enabled             = true # Trusted launch
  vtpm_enabled                    = true
  patch_mode                      = "AutomaticByPlatform" # Azure Update Manager, NO cron
  patch_assessment_mode           = "AutomaticByPlatform"
  reboot_setting                  = "IfRequired"
  provision_vm_agent              = true # run-command & extensions
  allow_extension_operations      = true
  tags                            = var.tags

  custom_data = base64encode(templatefile("${path.module}/cloud-init.yaml.tftpl", {
    key_vault_uri       = var.key_vault_uri
    identity_client_id  = azurerm_user_assigned_identity.vm.client_id
    site_address        = local.site_address
    db_host             = var.database.host
    db_name             = var.database.name
    db_user             = var.database.user
    vm_setup            = file("${path.module}/files/vm-setup.sh")
    app_secrets         = file("${path.module}/files/app-secrets.sh")
    app_secrets_service = file("${path.module}/files/app-secrets.service")
    sshd_hardening      = file("${path.module}/files/sshd-hardening.conf")
    docker_daemon       = file("${path.module}/files/daemon.json")
    audit_rules         = file("${path.module}/files/audit.rules")
    audit_syslog        = file("${path.module}/files/audit-syslog.conf")
  }))

  admin_ssh_key {
    username   = local.admin_username
    public_key = var.admin_ssh_public_key
  }

  # SystemAssigned - Azure Monitor Agent. UserAssigned - Key Vault
  identity {
    type         = "SystemAssigned, UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.vm.id]
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Premium_LRS" # P6 64 GB
    disk_size_gb         = 64
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  boot_diagnostics {} # Managed storage - serial log in portal

  depends_on = [azurerm_role_assignment.secrets]
}

# Logs & metrics

resource "azurerm_monitor_data_collection_rule" "main" {
  name                = "dcr-${var.name}"
  location            = var.location
  resource_group_name = var.resource_group_name
  kind                = "Linux"
  tags                = var.tags

  destinations {
    log_analytics {
      name                  = "logs"
      workspace_resource_id = var.log_analytics_workspace_id
    }
  }

  data_flow {
    streams      = ["Microsoft-Syslog", "Microsoft-Perf"]
    destinations = ["logs"]
  }

  data_sources {
    # local0 - containers (Docker syslog driver), local6 - auditd, auth - logins & sudo
    syslog {
      name           = "security-and-apps"
      facility_names = ["auth", "authpriv", "local0", "local6"]
      log_levels     = ["Info", "Notice", "Warning", "Error", "Critical", "Alert", "Emergency"]
      streams        = ["Microsoft-Syslog"]
    }

    syslog {
      name           = "system"
      facility_names = ["daemon", "kern", "syslog"]
      log_levels     = ["Warning", "Error", "Critical", "Alert", "Emergency"]
      streams        = ["Microsoft-Syslog"]
    }

    performance_counter {
      name                          = "basics"
      sampling_frequency_in_seconds = 60
      streams                       = ["Microsoft-Perf"]
      counter_specifiers = [
        "\\Processor(*)\\% Processor Time",
        "\\Memory(*)\\% Used Memory",
        "\\Logical Disk(*)\\% Used Space",
      ]
    }
  }
}

resource "azurerm_virtual_machine_extension" "monitor_agent" {
  name                       = "AzureMonitorLinuxAgent"
  virtual_machine_id         = azurerm_linux_virtual_machine.main.id
  publisher                  = "Microsoft.Azure.Monitor"
  type                       = "AzureMonitorLinuxAgent"
  type_handler_version       = "1.0"
  auto_upgrade_minor_version = true
  automatic_upgrade_enabled  = true
  tags                       = var.tags
}

resource "azurerm_monitor_data_collection_rule_association" "main" {
  name                    = "dcra-${var.name}"
  target_resource_id      = azurerm_linux_virtual_machine.main.id
  data_collection_rule_id = azurerm_monitor_data_collection_rule.main.id
}
