# =============================================================================
# OPA Policy - Storage (S3)
# Rules: encryption required, versioned, block public access, lifecycle rules
# =============================================================================

package terraform.storage

import future.keywords.in

# Deny unencrypted S3 buckets
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_s3_bucket"
    resource.change.after != null

    not has_encryption_configuration(resource)

    msg := sprintf(
        "S3 bucket '%s' must have server-side encryption configured.",
        [resource.address]
    )
}

# Deny S3 buckets without versioning
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_s3_bucket_versioning"
    resource.change.after != null

    versioning := resource.change.after.versioning_configuration[_]
    versioning.status != "Enabled"

    msg := sprintf(
        "S3 bucket '%s' must have versioning enabled.",
        [resource.address]
    )
}

# Deny S3 buckets with public access
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_s3_bucket_public_access_block"
    resource.change.after != null

    resource.change.after.block_public_acls == false

    msg := sprintf(
        "S3 bucket '%s' must block public ACLs.",
        [resource.address]
    )
}

deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_s3_bucket_public_access_block"
    resource.change.after != null

    resource.change.after.block_public_policy == false

    msg := sprintf(
        "S3 bucket '%s' must block public policies.",
        [resource.address]
    )
}

deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_s3_bucket_public_access_block"
    resource.change.after != null

    resource.change.after.ignore_public_acls == false

    msg := sprintf(
        "S3 bucket '%s' must ignore public ACLs.",
        [resource.address]
    )
}

deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_s3_bucket_public_access_block"
    resource.change.after != null

    resource.change.after.restrict_public_buckets == false

    msg := sprintf(
        "S3 bucket '%s' must restrict public buckets.",
        [resource.address]
    )
}

# Deny S3 buckets without lifecycle rules
deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_s3_bucket"
    resource.change.after != null

    not has_lifecycle_configuration(resource)

    msg := sprintf(
        "S3 bucket '%s' must have lifecycle rules configured to manage storage costs.",
        [resource.address]
    )
}

# Helper: check if bucket has encryption configuration
has_encryption_configuration(bucket_resource) {
    enc := input.resource_changes[_]
    enc.type == "aws_s3_bucket_server_side_encryption_configuration"
    enc.change.after != null
    enc.change.after.bucket == bucket_resource.change.after.bucket
}

# Alternative check for encryption via bucket reference
has_encryption_configuration(bucket_resource) {
    enc := input.resource_changes[_]
    enc.type == "aws_s3_bucket_server_side_encryption_configuration"
    enc.change.after != null
    contains(json.marshal(enc.change.after_unknown), "bucket")
}

# Helper: check if bucket has lifecycle configuration
has_lifecycle_configuration(bucket_resource) {
    lc := input.resource_changes[_]
    lc.type == "aws_s3_bucket_lifecycle_configuration"
    lc.change.after != null
    lc.change.after.bucket == bucket_resource.change.after.bucket
}

# Alternative check for lifecycle via bucket reference
has_lifecycle_configuration(bucket_resource) {
    lc := input.resource_changes[_]
    lc.type == "aws_s3_bucket_lifecycle_configuration"
    lc.change.after != null
    contains(json.marshal(lc.change.after_unknown), "bucket")
}
