# =============================================================================
# DNS Module - Main Configuration
# Provisions: Route53 hosted zone and records (A, CNAME, TXT, MX)
# =============================================================================

# -----------------------------------------------------------------------------
# Hosted Zone
# -----------------------------------------------------------------------------
resource "aws_route53_zone" "this" {
  name    = var.domain_name
  comment = "Managed by Terraform - ${var.project_name}"

  tags = merge(var.tags, {
    Name   = var.domain_name
    Domain = var.domain_name
  })
}

# -----------------------------------------------------------------------------
# A Records
# -----------------------------------------------------------------------------
resource "aws_route53_record" "a_records" {
  for_each = { for record in var.records : record.name => record if record.type == "A" }

  zone_id = aws_route53_zone.this.zone_id
  name    = each.value.name
  type    = "A"
  ttl     = each.value.ttl

  records = each.value.records

  # Alias configuration (for ALB/CloudFront)
  dynamic "alias" {
    for_each = each.value.alias != null ? [each.value.alias] : []
    content {
      name                   = alias.value.name
      zone_id                = alias.value.zone_id
      evaluate_target_health = alias.value.evaluate_target_health
    }
  }
}

# -----------------------------------------------------------------------------
# CNAME Records
# -----------------------------------------------------------------------------
resource "aws_route53_record" "cname_records" {
  for_each = { for record in var.records : record.name => record if record.type == "CNAME" }

  zone_id = aws_route53_zone.this.zone_id
  name    = each.value.name
  type    = "CNAME"
  ttl     = each.value.ttl

  records = each.value.records
}

# -----------------------------------------------------------------------------
# TXT Records
# -----------------------------------------------------------------------------
resource "aws_route53_record" "txt_records" {
  for_each = { for record in var.records : record.name => record if record.type == "TXT" }

  zone_id = aws_route53_zone.this.zone_id
  name    = each.value.name
  type    = "TXT"
  ttl     = each.value.ttl

  records = each.value.records
}

# -----------------------------------------------------------------------------
# MX Records
# -----------------------------------------------------------------------------
resource "aws_route53_record" "mx_records" {
  for_each = { for record in var.records : record.name => record if record.type == "MX" }

  zone_id = aws_route53_zone.this.zone_id
  name    = each.value.name
  type    = "MX"
  ttl     = each.value.ttl

  records = each.value.records
}

# -----------------------------------------------------------------------------
# AAAA Records (IPv6)
# -----------------------------------------------------------------------------
resource "aws_route53_record" "aaaa_records" {
  for_each = { for record in var.records : record.name => record if record.type == "AAAA" }

  zone_id = aws_route53_zone.this.zone_id
  name    = each.value.name
  type    = "AAAA"
  ttl     = each.value.ttl

  records = each.value.records
}

# -----------------------------------------------------------------------------
# NS Records (delegated sub-zones)
# -----------------------------------------------------------------------------
resource "aws_route53_record" "ns_records" {
  for_each = { for record in var.records : record.name => record if record.type == "NS" }

  zone_id = aws_route53_zone.this.zone_id
  name    = each.value.name
  type    = "NS"
  ttl     = each.value.ttl

  records = each.value.records
}
