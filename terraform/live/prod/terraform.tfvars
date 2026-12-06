# Subscription, SSH key, runner IP - from workflow (TF_VAR_*), NOT in Git
# VM size - picked by scripts/infrastructure.sh (first with capacity & quota)
environment         = "prod"
db_password_version = 1
bastion_enabled     = true
availability_test   = true
monitoring_location = "centralus" # Application Insights - MUST match global monitoring_location
