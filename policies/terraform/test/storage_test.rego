# =============================================================================
# OPA Tests - Storage Policy
# =============================================================================

package terraform.storage

import data.terraform.storage

# -----------------------------------------------------------------
# Test: S3 bucket with all protections should pass
# -----------------------------------------------------------------
test_s3_fully_compliant_allowed {
    not deny with input as {
        "resource_changes": [
            {
                "address": "module.s3.aws_s3_bucket.this",
                "type": "aws_s3_bucket",
                "change": {
                    "after": {
                        "bucket": "test-bucket"
                    }
                }
            },
            {
                "address": "module.s3.aws_s3_bucket_server_side_encryption_configuration.this",
                "type": "aws_s3_bucket_server_side_encryption_configuration",
                "change": {
                    "after": {
                        "bucket": "test-bucket"
                    }
                }
            },
            {
                "address": "module.s3.aws_s3_bucket_versioning.this",
                "type": "aws_s3_bucket_versioning",
                "change": {
                    "after": {
                        "bucket": "test-bucket",
                        "versioning_configuration": [{"status": "Enabled"}]
                    }
                }
            },
            {
                "address": "module.s3.aws_s3_bucket_public_access_block.this",
                "type": "aws_s3_bucket_public_access_block",
                "change": {
                    "after": {
                        "block_public_acls": true,
                        "block_public_policy": true,
                        "ignore_public_acls": true,
                        "restrict_public_buckets": true
                    }
                }
            },
            {
                "address": "module.s3.aws_s3_bucket_lifecycle_configuration.this",
                "type": "aws_s3_bucket_lifecycle_configuration",
                "change": {
                    "after": {
                        "bucket": "test-bucket"
                    }
                }
            }
        ]
    }
}

# -----------------------------------------------------------------
# Test: S3 bucket without encryption should be denied
# -----------------------------------------------------------------
test_s3_unencrypted_denied {
    some msg
    deny[msg] with input as {
        "resource_changes": [
            {
                "address": "module.s3.aws_s3_bucket.this",
                "type": "aws_s3_bucket",
                "change": {
                    "after": {
                        "bucket": "test-bucket"
                    }
                }
            },
            {
                "address": "module.s3.aws_s3_bucket_versioning.this",
                "type": "aws_s3_bucket_versioning",
                "change": {
                    "after": {
                        "bucket": "test-bucket",
                        "versioning_configuration": [{"status": "Enabled"}]
                    }
                }
            },
            {
                "address": "module.s3.aws_s3_bucket_public_access_block.this",
                "type": "aws_s3_bucket_public_access_block",
                "change": {
                    "after": {
                        "block_public_acls": true,
                        "block_public_policy": true,
                        "ignore_public_acls": true,
                        "restrict_public_buckets": true
                    }
                }
            },
            {
                "address": "module.s3.aws_s3_bucket_lifecycle_configuration.this",
                "type": "aws_s3_bucket_lifecycle_configuration",
                "change": {
                    "after": {
                        "bucket": "test-bucket"
                    }
                }
            }
        ]
    }
}

# -----------------------------------------------------------------
# Test: S3 bucket with public access should be denied
# -----------------------------------------------------------------
test_s3_public_access_denied {
    some msg
    deny[msg] with input as {
        "resource_changes": [
            {
                "address": "module.s3.aws_s3_bucket_public_access_block.this",
                "type": "aws_s3_bucket_public_access_block",
                "change": {
                    "after": {
                        "block_public_acls": false,
                        "block_public_policy": true,
                        "ignore_public_acls": true,
                        "restrict_public_buckets": true
                    }
                }
            }
        ]
    }
}

# -----------------------------------------------------------------
# Test: S3 bucket without versioning should be denied
# -----------------------------------------------------------------
test_s3_no_versioning_denied {
    some msg
    deny[msg] with input as {
        "resource_changes": [
            {
                "address": "module.s3.aws_s3_bucket_versioning.this",
                "type": "aws_s3_bucket_versioning",
                "change": {
                    "after": {
                        "bucket": "test-bucket",
                        "versioning_configuration": [{"status": "Suspended"}]
                    }
                }
            }
        ]
    }
}
