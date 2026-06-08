# =============================================================================
# Staging Environment - Variables
# =============================================================================

variable "aws_region" {
  description = "AWS region for the staging environment"
  type        = string
  default     = "us-east-1"
}

variable "vpc_cidr" {
  description = "CIDR block for the staging VPC"
  type        = string
  default     = "10.1.0.0/16"
}

variable "availability_zones" {
  description = "Availability zones for staging subnets"
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"]
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for public subnets"
  type        = list(string)
  default     = ["10.1.1.0/24", "10.1.2.0/24"]
}

variable "private_subnet_cidrs" {
  description = "CIDR blocks for private subnets"
  type        = list(string)
  default     = ["10.1.10.0/24", "10.1.11.0/24"]
}

variable "instance_type" {
  description = "EC2 instance type for staging webserver"
  type        = string
  default     = "t3.medium"
}

variable "ami_id" {
  description = "Specific AMI ID (empty for latest Packer AMI)"
  type        = string
  default     = ""
}

variable "admin_cidr" {
  description = "CIDR block allowed for SSH administration"
  type        = string
  default     = "10.0.0.0/8"
}
