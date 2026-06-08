# =============================================================================
# Production Environment - Root Module
# Configuration: Large instances, multi-AZ, high availability
# =============================================================================

locals {
  environment  = "prod"
  project_name = "iac-pipeline"

  common_tags = {
    Environment = local.environment
    Project     = local.project_name
    Owner       = "platform-team"
    ManagedBy   = "terraform"
  }
}

# -----------------------------------------------------------------------------
# VPC (multi-AZ, full HA)
# -----------------------------------------------------------------------------
module "vpc" {
  source = "../../modules/vpc"

  project_name         = "${local.project_name}-${local.environment}"
  vpc_cidr             = var.vpc_cidr
  availability_zones   = var.availability_zones
  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs
  enable_nat_gateway   = true
  enable_flow_logs     = true
  flow_log_retention_days = 90

  tags = local.common_tags
}

# -----------------------------------------------------------------------------
# Security Groups
# -----------------------------------------------------------------------------
module "web_sg" {
  source = "../../modules/security-group"

  name        = "${local.project_name}-${local.environment}-web"
  description = "Security group for web servers in production"
  vpc_id      = module.vpc.vpc_id

  ingress_rules = [
    {
      from_port                = 80
      to_port                  = 80
      protocol                 = "tcp"
      cidr_blocks              = ["0.0.0.0/0"]
      source_security_group_id = null
      description              = "Allow HTTP from anywhere (redirect to HTTPS)"
    },
    {
      from_port                = 443
      to_port                  = 443
      protocol                 = "tcp"
      cidr_blocks              = ["0.0.0.0/0"]
      source_security_group_id = null
      description              = "Allow HTTPS from anywhere"
    },
    {
      from_port                = 22
      to_port                  = 22
      protocol                 = "tcp"
      cidr_blocks              = [var.admin_cidr]
      source_security_group_id = null
      description              = "Allow SSH from admin CIDR only"
    }
  ]

  tags = local.common_tags
}

module "monitoring_sg" {
  source = "../../modules/security-group"

  name        = "${local.project_name}-${local.environment}-monitoring"
  description = "Security group for monitoring stack in production"
  vpc_id      = module.vpc.vpc_id

  ingress_rules = [
    {
      from_port                = 9090
      to_port                  = 9090
      protocol                 = "tcp"
      cidr_blocks              = [var.vpc_cidr]
      source_security_group_id = null
      description              = "Allow Prometheus from VPC"
    },
    {
      from_port                = 3000
      to_port                  = 3000
      protocol                 = "tcp"
      cidr_blocks              = [var.admin_cidr]
      source_security_group_id = null
      description              = "Allow Grafana from admin CIDR"
    },
    {
      from_port                = 9100
      to_port                  = 9100
      protocol                 = "tcp"
      cidr_blocks              = [var.vpc_cidr]
      source_security_group_id = null
      description              = "Allow Node Exporter from VPC"
    },
    {
      from_port                = 9093
      to_port                  = 9093
      protocol                 = "tcp"
      cidr_blocks              = [var.vpc_cidr]
      source_security_group_id = null
      description              = "Allow Alertmanager from VPC"
    }
  ]

  tags = local.common_tags
}

# -----------------------------------------------------------------------------
# Compute - Web Servers (ASG, multi-AZ, HA)
# -----------------------------------------------------------------------------
module "webserver" {
  source = "../../modules/compute"

  project_name           = local.project_name
  name                   = "webserver"
  ami_id                 = var.ami_id
  instance_type          = var.instance_type
  subnet_id              = module.vpc.private_subnet_ids[0]
  vpc_security_group_ids = [module.web_sg.security_group_id]
  associate_public_ip    = false
  enable_monitoring      = true
  root_volume_size       = 50
  root_volume_type       = "gp3"
  data_volume_size       = 100
  data_volume_type       = "gp3"
  enable_asg             = true
  asg_min_size           = 3
  asg_max_size           = 10
  asg_desired_capacity   = 3
  asg_subnet_ids         = module.vpc.private_subnet_ids
  asg_health_check_type  = "ELB"

  user_data = <<-EOF
    #!/bin/bash
    set -e
    apt-get update -y
    apt-get upgrade -y
    echo "Production webserver provisioned at $(date)" >> /var/log/provision.log
  EOF

  tags = merge(local.common_tags, {
    Role = "webserver"
    App  = "web-app"
    Tier = "production"
  })
}

# -----------------------------------------------------------------------------
# S3 - Application Assets (production-grade)
# -----------------------------------------------------------------------------
module "app_assets" {
  source = "../../modules/s3"

  bucket_name        = "${local.project_name}-${local.environment}-assets"
  enable_versioning  = true
  block_public_access = true
  sse_algorithm      = "AES256"

  lifecycle_rules = [
    {
      id                                     = "archive-old-assets"
      enabled                                = true
      prefix                                 = ""
      transition_days                        = 90
      transition_storage_class               = "STANDARD_IA"
      expiration_days                        = 730
      noncurrent_version_transition_days     = 30
      noncurrent_version_storage_class       = "GLACIER"
      noncurrent_version_expiration_days     = 365
    }
  ]

  tags = local.common_tags
}

# -----------------------------------------------------------------------------
# S3 - Logs (production-grade retention)
# -----------------------------------------------------------------------------
module "logs_bucket" {
  source = "../../modules/s3"

  bucket_name        = "${local.project_name}-${local.environment}-logs"
  enable_versioning  = true
  block_public_access = true

  lifecycle_rules = [
    {
      id                                     = "archive-logs"
      enabled                                = true
      prefix                                 = ""
      transition_days                        = 30
      transition_storage_class               = "GLACIER"
      expiration_days                        = 365
      noncurrent_version_transition_days     = null
      noncurrent_version_storage_class       = null
      noncurrent_version_expiration_days     = null
    }
  ]

  tags = local.common_tags
}

# -----------------------------------------------------------------------------
# DNS - Production Records
# -----------------------------------------------------------------------------
module "dns" {
  source = "../../modules/dns"

  project_name = local.project_name
  domain_name  = var.domain_name

  records = var.dns_records

  tags = local.common_tags
}
