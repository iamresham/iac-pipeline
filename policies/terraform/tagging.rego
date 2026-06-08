# =============================================================================
# OPA Policy - Tagging Standards
# Rules: all resources must have Environment, Project, Owner, ManagedBy tags
# =============================================================================

package terraform.tagging

import future.keywords.in

# Required tags for all taggable resources
required_tags := {"Environment", "Project", "Owner", "ManagedBy"}

# Resource types that support tagging
taggable_resource_types := {
    "aws_vpc",
    "aws_subnet",
    "aws_internet_gateway",
    "aws_nat_gateway",
    "aws_route_table",
    "aws_security_group",
    "aws_instance",
    "aws_ebs_volume",
    "aws_launch_template",
    "aws_autoscaling_group",
    "aws_s3_bucket",
    "aws_dynamodb_table",
    "aws_route53_zone",
    "aws_lb",
    "aws_lb_target_group",
    "aws_rds_cluster",
    "aws_rds_cluster_instance",
    "aws_iam_role",
    "aws_eip",
    "aws_key_pair",
}

# Deny resources missing required tags
deny[msg] {
    resource := input.resource_changes[_]
    resource.type in taggable_resource_types
    resource.change.after != null

    tags := object.get(resource.change.after, "tags", {})
    missing := {tag | tag := required_tags[_]; not tags[tag]}
    count(missing) > 0

    msg := sprintf(
        "Resource '%s' (%s) is missing required tags: %s",
        [resource.address, resource.type, concat(", ", sort(missing))]
    )
}

# Deny resources with empty tag values
deny[msg] {
    resource := input.resource_changes[_]
    resource.type in taggable_resource_types
    resource.change.after != null

    tags := object.get(resource.change.after, "tags", {})
    tag := required_tags[_]
    tags[tag] == ""

    msg := sprintf(
        "Resource '%s' has an empty value for required tag '%s'.",
        [resource.address, tag]
    )
}

# Deny invalid Environment tag values
valid_environments := {"dev", "staging", "prod", "shared", "test"}

deny[msg] {
    resource := input.resource_changes[_]
    resource.type in taggable_resource_types
    resource.change.after != null

    tags := object.get(resource.change.after, "tags", {})
    env := tags.Environment
    env != ""
    not env in valid_environments

    msg := sprintf(
        "Resource '%s' has invalid Environment tag '%s'. Must be one of: %s",
        [resource.address, env, concat(", ", sort(valid_environments))]
    )
}

# Deny invalid ManagedBy tag values
valid_managed_by := {"terraform", "ansible", "packer", "manual", "cloudformation"}

deny[msg] {
    resource := input.resource_changes[_]
    resource.type in taggable_resource_types
    resource.change.after != null

    tags := object.get(resource.change.after, "tags", {})
    managed := tags.ManagedBy
    managed != ""
    not managed in valid_managed_by

    msg := sprintf(
        "Resource '%s' has invalid ManagedBy tag '%s'. Must be one of: %s",
        [resource.address, managed, concat(", ", sort(valid_managed_by))]
    )
}
