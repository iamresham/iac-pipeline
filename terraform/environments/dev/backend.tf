# =============================================================================
# Dev Environment - Backend Configuration
# S3 remote state with DynamoDB locking
# =============================================================================

terraform {
  backend "s3" {
    bucket         = "iac-pipeline-state-dev"
    key            = "dev/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "iac-pipeline-lock-dev"

    # Skip credentials validation during init (for CI)
    skip_credentials_validation = false
    skip_metadata_api_check     = false
  }
}
