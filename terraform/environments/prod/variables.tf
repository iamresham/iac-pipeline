# =============================================================================
# Production Environment - Variables
# =============================================================================

variable "aws_region" {
  description = "AWS region for the production environment"
  type        = string
  default     = "us-east-1"
}

variable "vpc_cidr" {
  description = "CIDR block for the production VPC"
  type        = string
  default     = "10.2.0.0/16"
}

variable "availability_zones" {
  description = "Availability zones for production subnets"
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b", "us-east-1c"]
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for public subnets"
  type        = list(string)
  default     = ["10.2.1.0/24", "10.2.2.0/24", "10.2.3.0/24"]
}

variable "private_subnet_cidrs" {
  description = "CIDR blocks for private subnets"
  type        = list(string)
  default     = ["10.2.10.0/24", "10.2.11.0/24", "10.2.12.0/24"]
}

variable "instance_type" {
  description = "EC2 instance type for production webserver"
  type        = string
  default     = "t3.large"
}

variable "ami_id" {
  description = "Specific AMI ID for Packer-built image"
  type        = string
  default     = ""
}

variable "admin_cidr" {
  description = "CIDR block allowed for SSH administration"
  type        = string
  default     = "10.0.0.0/8"
}

variable "domain_name" {
  description = "Production domain name"
  type        = string
  default     = "app.example.com"
}

variable "dns_records" {
  description = "DNS records for the production domain"
  type = list(object({
    name    = string
    type    = string
    ttl     = number
    records = list(string)
    alias = optional(object({
      name                   = string
      zone_id                = string
      evaluate_target_health = bool
    }))
  }))
  default = []
}
