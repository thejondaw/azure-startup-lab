# Subscription, SSH key, runner IP - from workflow (TF_VAR_*), NOT in Git
environment         = "prod"
vm_size             = "Standard_B2ats_v2"
db_password_version = 1
bastion_enabled     = true
availability_test   = true
monitoring_location = "westus2" # Application Insights - NOT in every region
