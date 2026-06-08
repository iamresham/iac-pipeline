# =============================================================================
# Dev Environment - Variables
# =============================================================================

variable "aws_region" {
  description = "AWS region for the dev environment"
  type        = string
  default     = "us-east-1"
}

variable "vpc_cidr" {
  description = "CIDR block for the dev VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "availability_zones" {
  description = "Availability zones for dev subnets"
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"]
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for public subnets"
  type        = list(string)
  default     = ["10.0.1.0/24"]
}

variable "private_subnet_cidrs" {
  description = "CIDR blocks for private subnets"
  type        = list(string)
  default     = ["10.0.10.0/24"]
}

variable "enable_nat_gateway" {
  description = "Enable NAT gateway for private subnets"
  type        = bool
  default     = true
}

variable "instance_type" {
  description = "EC2 instance type for dev webserver"
  type        = string
  default     = "t3.micro"
}

variable "ami_id" {
  description = "Specific AMI ID (empty for latest Ubuntu)"
  type        = string
  default     = ""
}

variable "admin_cidr" {
  description = "CIDR block allowed for SSH administration"
  type        = string
  default     = "10.0.0.0/8"
}
