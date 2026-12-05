# Subscription, SSH key, runner IP - from workflow (TF_VAR_*), NOT in Git
environment         = "prod"
vm_size             = "Standard_B1s" # Basv2 quota = 0 on new subscriptions
db_password_version = 1
bastion_enabled     = true
availability_test   = true
monitoring_location = "centralus" # Application Insights - MUST match global monitoring_location
