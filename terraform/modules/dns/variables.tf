# =============================================================================
# DNS Module - Variables
# =============================================================================

variable "project_name" {
  description = "Name of the project, used for resource descriptions"
  type        = string
}

variable "domain_name" {
  description = "The domain name for the hosted zone"
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z0-9][a-zA-Z0-9-]{0,61}[a-zA-Z0-9]\\.[a-zA-Z]{2,}$", var.domain_name))
    error_message = "Domain name must be a valid domain."
  }
}

variable "records" {
  description = "List of DNS records to create"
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

  validation {
    condition = alltrue([
      for record in var.records : contains(["A", "AAAA", "CNAME", "TXT", "MX", "NS", "SRV", "CAA"], record.type)
    ])
    error_message = "Record type must be one of: A, AAAA, CNAME, TXT, MX, NS, SRV, CAA."
  }
}

variable "tags" {
  description = "Map of tags to apply to all resources"
  type        = map(string)
  default     = {}
}
