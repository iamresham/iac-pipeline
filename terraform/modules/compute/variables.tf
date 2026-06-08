# =============================================================================
# Compute Module - Variables
# =============================================================================

variable "project_name" {
  description = "Name of the project, used for resource naming"
  type        = string
}

variable "name" {
  description = "Name identifier for this compute resource"
  type        = string
}

variable "ami_id" {
  description = "Specific AMI ID to use. If empty, uses ami_name_filter to find latest"
  type        = string
  default     = ""
}

variable "ami_name_filter" {
  description = "AMI name filter pattern when ami_id is not specified"
  type        = string
  default     = "ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"
}

variable "ami_owner" {
  description = "AWS account ID of the AMI owner for filtering"
  type        = string
  default     = "099720109477" # Canonical (Ubuntu)
}

variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "t3.micro"

  validation {
    condition     = can(regex("^t[23]\\.|m[56]\\.|c[56]\\.|r[56]\\.", var.instance_type))
    error_message = "Instance type must be from approved list (t2, t3, m5, m6, c5, c6, r5, r6 families)."
  }
}

variable "key_name" {
  description = "Name of existing SSH key pair (used when create_key_pair is false)"
  type        = string
  default     = ""
}

variable "create_key_pair" {
  description = "Whether to create a new SSH key pair"
  type        = bool
  default     = false
}

variable "public_key" {
  description = "SSH public key material for key pair creation"
  type        = string
  default     = ""
}

variable "subnet_id" {
  description = "Subnet ID for single instance deployment"
  type        = string
  default     = ""
}

variable "vpc_security_group_ids" {
  description = "List of security group IDs to attach to the instance"
  type        = list(string)
}

variable "associate_public_ip" {
  description = "Whether to associate a public IP address with the instance"
  type        = bool
  default     = false
}

variable "user_data" {
  description = "User data script content (inline)"
  type        = string
  default     = ""
}

variable "user_data_file" {
  description = "Path to user data script file"
  type        = string
  default     = ""
}

variable "enable_monitoring" {
  description = "Whether to enable detailed CloudWatch monitoring"
  type        = bool
  default     = true
}

variable "root_volume_size" {
  description = "Size of the root EBS volume in GB"
  type        = number
  default     = 20

  validation {
    condition     = var.root_volume_size >= 8 && var.root_volume_size <= 1000
    error_message = "Root volume size must be between 8 and 1000 GB."
  }
}

variable "root_volume_type" {
  description = "Type of the root EBS volume"
  type        = string
  default     = "gp3"

  validation {
    condition     = contains(["gp2", "gp3", "io1", "io2"], var.root_volume_type)
    error_message = "Root volume type must be gp2, gp3, io1, or io2."
  }
}

variable "root_volume_device_name" {
  description = "Device name for the root volume"
  type        = string
  default     = "/dev/sda1"
}

variable "data_volume_size" {
  description = "Size of additional data EBS volume in GB (0 to disable)"
  type        = number
  default     = 0
}

variable "data_volume_type" {
  description = "Type of the data EBS volume"
  type        = string
  default     = "gp3"
}

variable "data_volume_device_name" {
  description = "Device name for the data volume"
  type        = string
  default     = "/dev/sdb"
}

variable "enable_asg" {
  description = "Whether to use Auto Scaling Group instead of single instance"
  type        = bool
  default     = false
}

variable "asg_min_size" {
  description = "Minimum number of instances in ASG"
  type        = number
  default     = 1
}

variable "asg_max_size" {
  description = "Maximum number of instances in ASG"
  type        = number
  default     = 4
}

variable "asg_desired_capacity" {
  description = "Desired number of instances in ASG"
  type        = number
  default     = 2
}

variable "asg_subnet_ids" {
  description = "List of subnet IDs for ASG (required when enable_asg is true)"
  type        = list(string)
  default     = []
}

variable "asg_health_check_type" {
  description = "Health check type for ASG (EC2 or ELB)"
  type        = string
  default     = "EC2"

  validation {
    condition     = contains(["EC2", "ELB"], var.asg_health_check_type)
    error_message = "ASG health check type must be EC2 or ELB."
  }
}

variable "asg_health_check_grace_period" {
  description = "Grace period in seconds before ASG health checks begin"
  type        = number
  default     = 300
}

variable "target_group_arns" {
  description = "List of target group ARNs for ASG"
  type        = list(string)
  default     = []
}

variable "allowed_s3_bucket_arns" {
  description = "List of S3 bucket ARNs the instance is allowed to access"
  type        = list(string)
  default     = []
}

variable "tags" {
  description = "Map of tags to apply to all resources"
  type        = map(string)
  default     = {}
}
