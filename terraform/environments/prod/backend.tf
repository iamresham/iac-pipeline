# =============================================================================
# Production Environment - Backend Configuration
# S3 remote state with DynamoDB locking (separate from dev/staging)
# =============================================================================

terraform {
  backend "s3" {
    bucket         = "iac-pipeline-state-prod"
    key            = "prod/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "iac-pipeline-lock-prod"

    skip_credentials_validation = false
    skip_metadata_api_check     = false
  }
}
