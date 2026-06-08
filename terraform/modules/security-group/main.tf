# =============================================================================
# Security Group Module - Main Configuration
# Provisions: Security group with dynamic ingress/egress rules
# =============================================================================

# -----------------------------------------------------------------------------
# Security Group
# -----------------------------------------------------------------------------
resource "aws_security_group" "this" {
  name_prefix = "${var.name}-"
  description = var.description
  vpc_id      = var.vpc_id

  tags = merge(var.tags, {
    Name = var.name
  })

  lifecycle {
    create_before_destroy = true
  }
}

# -----------------------------------------------------------------------------
# Dynamic Ingress Rules
# -----------------------------------------------------------------------------
resource "aws_security_group_rule" "ingress" {
  count = length(var.ingress_rules)

  type              = "ingress"
  security_group_id = aws_security_group.this.id

  from_port   = var.ingress_rules[count.index].from_port
  to_port     = var.ingress_rules[count.index].to_port
  protocol    = var.ingress_rules[count.index].protocol
  description = var.ingress_rules[count.index].description

  # Use cidr_blocks OR source_security_group_id
  cidr_blocks              = var.ingress_rules[count.index].cidr_blocks
  source_security_group_id = var.ingress_rules[count.index].source_security_group_id

  lifecycle {
    create_before_destroy = true
  }
}

# -----------------------------------------------------------------------------
# Dynamic Egress Rules
# -----------------------------------------------------------------------------
resource "aws_security_group_rule" "egress" {
  count = length(var.egress_rules)

  type              = "egress"
  security_group_id = aws_security_group.this.id

  from_port   = var.egress_rules[count.index].from_port
  to_port     = var.egress_rules[count.index].to_port
  protocol    = var.egress_rules[count.index].protocol
  description = var.egress_rules[count.index].description

  cidr_blocks              = var.egress_rules[count.index].cidr_blocks
  source_security_group_id = var.egress_rules[count.index].source_security_group_id

  lifecycle {
    create_before_destroy = true
  }
}

# -----------------------------------------------------------------------------
# Default Egress (allow all outbound if no custom egress rules specified)
# -----------------------------------------------------------------------------
resource "aws_security_group_rule" "default_egress" {
  count = var.allow_all_egress && length(var.egress_rules) == 0 ? 1 : 0

  type              = "egress"
  security_group_id = aws_security_group.this.id

  from_port   = 0
  to_port     = 0
  protocol    = "-1"
  cidr_blocks = ["0.0.0.0/0"]
  description = "Allow all outbound traffic (default)"

  lifecycle {
    create_before_destroy = true
  }
}
