# =============================================================================
# OPA Policy - Security Groups
# Rules: no 0.0.0.0/0 on sensitive ports, descriptions required
# =============================================================================

package terraform.security

import future.keywords.in

# Ports that must never be open to 0.0.0.0/0
restricted_ports := {
    22,    # SSH
    3389,  # RDP
    3306,  # MySQL
    5432,  # PostgreSQL
    6379,  # Redis
    27017, # MongoDB
    9200,  # Elasticsearch
    9300,  # Elasticsearch transport
}

# Deny security group rules allowing 0.0.0.0/0 on restricted ports
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_security_group_rule"
    resource.change.after != null
    resource.change.after.type == "ingress"

    cidr := resource.change.after.cidr_blocks[_]
    cidr == "0.0.0.0/0"

    from_port := resource.change.after.from_port
    to_port := resource.change.after.to_port

    # Check if any restricted port falls within the rule range
    port := restricted_ports[_]
    port >= from_port
    port <= to_port

    msg := sprintf(
        "Security group rule '%s' allows 0.0.0.0/0 on restricted port %d. Restrict to specific CIDR blocks.",
        [resource.address, port]
    )
}

# Deny security group rules allowing 0.0.0.0/0 on all ports (from_port=0, to_port=65535)
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_security_group_rule"
    resource.change.after != null
    resource.change.after.type == "ingress"

    cidr := resource.change.after.cidr_blocks[_]
    cidr == "0.0.0.0/0"

    resource.change.after.from_port == 0
    resource.change.after.to_port == 65535

    msg := sprintf(
        "Security group rule '%s' allows 0.0.0.0/0 on ALL ports (0-65535). This is extremely dangerous.",
        [resource.address]
    )
}

# Deny security group rules without descriptions
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_security_group_rule"
    resource.change.after != null

    description := object.get(resource.change.after, "description", "")
    description == ""

    msg := sprintf(
        "Security group rule '%s' must have a description explaining its purpose.",
        [resource.address]
    )
}

# Deny security groups without descriptions
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_security_group"
    resource.change.after != null

    description := object.get(resource.change.after, "description", "")
    description == ""

    msg := sprintf(
        "Security group '%s' must have a description.",
        [resource.address]
    )
}

# Deny inline ingress rules in security groups (use separate rules instead)
warn[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_security_group"
    resource.change.after != null

    ingress := resource.change.after.ingress
    count(ingress) > 0

    msg := sprintf(
        "Security group '%s' uses inline ingress rules. Use aws_security_group_rule resources for better manageability.",
        [resource.address]
    )
}

# Deny IPv6 unrestricted access on restricted ports
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_security_group_rule"
    resource.change.after != null
    resource.change.after.type == "ingress"

    cidr := resource.change.after.ipv6_cidr_blocks[_]
    cidr == "::/0"

    from_port := resource.change.after.from_port
    to_port := resource.change.after.to_port

    port := restricted_ports[_]
    port >= from_port
    port <= to_port

    msg := sprintf(
        "Security group rule '%s' allows ::/0 (IPv6) on restricted port %d.",
        [resource.address, port]
    )
}
