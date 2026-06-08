# =============================================================================
# Shared Infrastructure - Main Configuration
# Provisions: State S3 bucket, DynamoDB lock table, shared DNS zone, shared VPC
# These resources are shared across all environments
# =============================================================================

locals {
  project_name = "iac-pipeline"

  common_tags = {
    Environment = "shared"
    Project     = local.project_name
    Owner       = "platform-team"
    ManagedBy   = "terraform"
  }

  environments = ["dev", "staging", "prod"]
}

# -----------------------------------------------------------------------------
# S3 Bucket - Terraform Remote State
# One bucket per environment for state isolation
# -----------------------------------------------------------------------------
resource "aws_s3_bucket" "state" {
  for_each = toset(local.environments)

  bucket = "${local.project_name}-state-${each.key}"

  tags = merge(local.common_tags, {
    Name    = "${local.project_name}-state-${each.key}"
    Purpose = "terraform-state"
  })
}

resource "aws_s3_bucket_versioning" "state" {
  for_each = toset(local.environments)

  bucket = aws_s3_bucket.state[each.key].id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  for_each = toset(local.environments)

  bucket = aws_s3_bucket.state[each.key].id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  for_each = toset(local.environments)

  bucket = aws_s3_bucket.state[each.key].id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# -----------------------------------------------------------------------------
# DynamoDB Tables - State Locking
# -----------------------------------------------------------------------------
resource "aws_dynamodb_table" "lock" {
  for_each = toset(local.environments)

  name         = "${local.project_name}-lock-${each.key}"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "LockID"

  attribute {
    name = "LockID"
    type = "S"
  }

  point_in_time_recovery {
    enabled = true
  }

  tags = merge(local.common_tags, {
    Name    = "${local.project_name}-lock-${each.key}"
    Purpose = "terraform-locking"
  })
}

# -----------------------------------------------------------------------------
# Shared DNS Zone (delegated from parent domain)
# -----------------------------------------------------------------------------
resource "aws_route53_zone" "shared" {
  name    = var.shared_domain
  comment = "Shared hosted zone for ${local.project_name} - managed by Terraform"

  tags = merge(local.common_tags, {
    Name = var.shared_domain
  })
}

# -----------------------------------------------------------------------------
# Shared VPC (for shared services: monitoring, CI/CD runners, bastion)
# -----------------------------------------------------------------------------
module "shared_vpc" {
  source = "../modules/vpc"

  project_name         = "${local.project_name}-shared"
  vpc_cidr             = var.shared_vpc_cidr
  availability_zones   = var.shared_availability_zones
  public_subnet_cidrs  = var.shared_public_subnet_cidrs
  private_subnet_cidrs = var.shared_private_subnet_cidrs
  enable_nat_gateway   = true
  enable_flow_logs     = true
  flow_log_retention_days = 90

  tags = local.common_tags
}

# -----------------------------------------------------------------------------
# VPC Peering (shared VPC <-> environment VPCs, configured in env modules)
# -----------------------------------------------------------------------------

# -----------------------------------------------------------------------------
# KMS Key (shared encryption key for sensitive resources)
# -----------------------------------------------------------------------------
resource "aws_kms_key" "shared" {
  description             = "Shared encryption key for ${local.project_name}"
  deletion_window_in_days = 30
  enable_key_rotation     = true

  tags = merge(local.common_tags, {
    Name = "${local.project_name}-shared-key"
  })
}

resource "aws_kms_alias" "shared" {
  name          = "alias/${local.project_name}-shared"
  target_key_id = aws_kms_key.shared.key_id
}
