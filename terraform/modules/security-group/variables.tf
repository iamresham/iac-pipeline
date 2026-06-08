# =============================================================================
# Security Group Module - Variables
# =============================================================================

variable "name" {
  description = "Name of the security group"
  type        = string
}

variable "description" {
  description = "Description of the security group"
  type        = string

  validation {
    condition     = length(var.description) > 0
    error_message = "Security group description must not be empty."
  }
}

variable "vpc_id" {
  description = "VPC ID where the security group will be created"
  type        = string
}

variable "ingress_rules" {
  description = "List of ingress rules to apply to the security group"
  type = list(object({
    from_port                = number
    to_port                  = number
    protocol                 = string
    cidr_blocks              = list(string)
    source_security_group_id = string
    description              = string
  }))
  default = []

  validation {
    condition = alltrue([
      for rule in var.ingress_rules : rule.description != ""
    ])
    error_message = "All ingress rules must have a non-empty description."
  }
}

variable "egress_rules" {
  description = "List of egress rules to apply to the security group"
  type = list(object({
    from_port                = number
    to_port                  = number
    protocol                 = string
    cidr_blocks              = list(string)
    source_security_group_id = string
    description              = string
  }))
  default = []
}

variable "allow_all_egress" {
  description = "Whether to allow all outbound traffic when no custom egress rules are defined"
  type        = bool
  default     = true
}

variable "tags" {
  description = "Map of tags to apply to all resources"
  type        = map(string)
  default     = {}
}
