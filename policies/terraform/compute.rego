# =============================================================================
# OPA Policy - Compute
# Rules: no public IP, approved instance types, monitoring enabled
# =============================================================================

package terraform.compute

import future.keywords.in

# Approved instance types for cost control
approved_instance_types := {
    "t3.micro", "t3.small", "t3.medium", "t3.large",
    "t3a.micro", "t3a.small", "t3a.medium", "t3a.large",
    "m5.large", "m5.xlarge", "m5.2xlarge",
    "m6i.large", "m6i.xlarge", "m6i.2xlarge",
    "c5.large", "c5.xlarge", "c5.2xlarge",
    "c6i.large", "c6i.xlarge", "c6i.2xlarge",
    "r5.large", "r5.xlarge",
    "r6i.large", "r6i.xlarge"
}

# Deny instances with public IP association
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_instance"
    resource.change.after != null
    resource.change.after.associate_public_ip_address == true

    msg := sprintf(
        "Instance '%s' must not have a public IP. Use NAT gateway or load balancer for internet access.",
        [resource.address]
    )
}

# Deny unapproved instance types
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_instance"
    resource.change.after != null

    instance_type := resource.change.after.instance_type
    not instance_type in approved_instance_types

    msg := sprintf(
        "Instance '%s' uses unapproved type '%s'. Approved types: t3, t3a, m5, m6i, c5, c6i, r5, r6i families.",
        [resource.address, instance_type]
    )
}

# Deny instances without detailed monitoring
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_instance"
    resource.change.after != null
    resource.change.after.monitoring == false

    msg := sprintf(
        "Instance '%s' must have detailed monitoring enabled.",
        [resource.address]
    )
}

# Deny unencrypted root volumes
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_instance"
    resource.change.after != null

    root_block := resource.change.after.root_block_device[_]
    root_block.encrypted == false

    msg := sprintf(
        "Instance '%s' root volume must be encrypted.",
        [resource.address]
    )
}

# Deny unencrypted EBS volumes
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_ebs_volume"
    resource.change.after != null
    resource.change.after.encrypted == false

    msg := sprintf(
        "EBS volume '%s' must be encrypted.",
        [resource.address]
    )
}

# Deny instances without an IAM instance profile
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_instance"
    resource.change.after != null

    not resource.change.after.iam_instance_profile
    not contains(json.marshal(resource.change.after_unknown), "iam_instance_profile")

    msg := sprintf(
        "Instance '%s' must have an IAM instance profile attached.",
        [resource.address]
    )
}

# Deny instances using IMDSv1 (must require IMDSv2)
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_instance"
    resource.change.after != null

    metadata := resource.change.after.metadata_options[_]
    metadata.http_tokens != "required"

    msg := sprintf(
        "Instance '%s' must require IMDSv2 (http_tokens = 'required').",
        [resource.address]
    )
}

# Deny launch templates without monitoring enabled
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_launch_template"
    resource.change.after != null

    monitoring := resource.change.after.monitoring[_]
    monitoring.enabled == false

    msg := sprintf(
        "Launch template '%s' must have monitoring enabled.",
        [resource.address]
    )
}
