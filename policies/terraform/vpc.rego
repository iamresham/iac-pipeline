# =============================================================================
# OPA Policy - VPC
# Rules: flow logs required, /16 or smaller CIDR, minimum 2 AZs
# =============================================================================

package terraform.vpc

import future.keywords.in

# Deny VPCs without flow logs enabled
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_vpc"
    resource.change.after != null

    # Check if flow log resource exists for this VPC
    not has_flow_log(resource)
    msg := sprintf(
        "VPC '%s' must have VPC flow logs enabled. Add an aws_flow_log resource.",
        [resource.address]
    )
}

# Deny VPCs with CIDR larger than /16
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_vpc"
    resource.change.after != null

    cidr := resource.change.after.cidr_block
    cidr_prefix := to_number(split("/", cidr)[1])
    cidr_prefix < 16

    msg := sprintf(
        "VPC '%s' CIDR '%s' is larger than /16 (prefix %d). Use /16 or smaller.",
        [resource.address, cidr, cidr_prefix]
    )
}

# Deny configurations with fewer than 2 availability zones
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_subnet"
    resource.change.after != null

    # Collect unique AZs across all subnets
    azs := {r.change.after.availability_zone |
        r := input.resource_changes[_]
        r.type == "aws_subnet"
        r.change.after != null
    }

    count(azs) < 2

    msg := sprintf(
        "VPC must span at least 2 availability zones for high availability. Found: %d AZs.",
        [count(azs)]
    )
}

# Deny subnets without proper naming tags
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_subnet"
    resource.change.after != null

    tags := object.get(resource.change.after, "tags", {})
    not tags.Name

    msg := sprintf(
        "Subnet '%s' must have a 'Name' tag.",
        [resource.address]
    )
}

# Deny VPCs without DNS support enabled
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_vpc"
    resource.change.after != null
    resource.change.after.enable_dns_support == false

    msg := sprintf(
        "VPC '%s' must have DNS support enabled.",
        [resource.address]
    )
}

# Deny VPCs without DNS hostnames enabled
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_vpc"
    resource.change.after != null
    resource.change.after.enable_dns_hostnames == false

    msg := sprintf(
        "VPC '%s' must have DNS hostnames enabled.",
        [resource.address]
    )
}

# Helper: check if a flow log exists for the VPC
has_flow_log(vpc_resource) {
    flow_log := input.resource_changes[_]
    flow_log.type == "aws_flow_log"
    flow_log.change.after != null
    flow_log.change.after.vpc_id == vpc_resource.change.after.id
}

# Alternative: flow log referencing by vpc_id expression
has_flow_log(vpc_resource) {
    flow_log := input.resource_changes[_]
    flow_log.type == "aws_flow_log"
    flow_log.change.after != null
    contains(json.marshal(flow_log.change.after_unknown), "vpc_id")
}
