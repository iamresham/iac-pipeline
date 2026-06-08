# =============================================================================
# Shared Infrastructure - Variables
# =============================================================================

variable "aws_region" {
  description = "AWS region for shared infrastructure"
  type        = string
  default     = "us-east-1"
}

variable "shared_domain" {
  description = "Shared domain name for Route53 hosted zone"
  type        = string
  default     = "iac-pipeline.example.com"
}

variable "shared_vpc_cidr" {
  description = "CIDR block for the shared VPC"
  type        = string
  default     = "10.99.0.0/16"
}

variable "shared_availability_zones" {
  description = "Availability zones for shared VPC"
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"]
}

variable "shared_public_subnet_cidrs" {
  description = "CIDR blocks for shared VPC public subnets"
  type        = list(string)
  default     = ["10.99.1.0/24", "10.99.2.0/24"]
}

variable "shared_private_subnet_cidrs" {
  description = "CIDR blocks for shared VPC private subnets"
  type        = list(string)
  default     = ["10.99.10.0/24", "10.99.11.0/24"]
}
