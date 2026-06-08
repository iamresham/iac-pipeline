# =============================================================================
# DNS Module - Outputs
# =============================================================================

output "zone_id" {
  description = "The hosted zone ID"
  value       = aws_route53_zone.this.zone_id
}

output "name_servers" {
  description = "List of name servers for the hosted zone"
  value       = aws_route53_zone.this.name_servers
}

output "zone_arn" {
  description = "The ARN of the hosted zone"
  value       = aws_route53_zone.this.arn
}

output "domain_name" {
  description = "The domain name of the hosted zone"
  value       = aws_route53_zone.this.name
}
