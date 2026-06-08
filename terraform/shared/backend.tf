# =============================================================================
# Shared Infrastructure - Backend Configuration
# =============================================================================

terraform {
  backend "s3" {
    bucket         = "iac-pipeline-state-shared"
    key            = "shared/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "iac-pipeline-lock-shared"

    skip_credentials_validation = false
    skip_metadata_api_check     = false
  }
}
