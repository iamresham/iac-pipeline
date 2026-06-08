# =============================================================================
# OPA Tests - VPC Policy
# =============================================================================

package terraform.vpc

import data.terraform.vpc

# -----------------------------------------------------------------
# Test: VPC with flow logs should pass
# -----------------------------------------------------------------
test_vpc_with_flow_logs_allowed {
    not deny with input as {
        "resource_changes": [
            {
                "address": "module.vpc.aws_vpc.this",
                "type": "aws_vpc",
                "change": {
                    "after": {
                        "cidr_block": "10.0.0.0/16",
                        "enable_dns_support": true,
                        "enable_dns_hostnames": true,
                        "tags": {"Name": "test-vpc"}
                    }
                }
            },
            {
                "address": "module.vpc.aws_flow_log.this",
                "type": "aws_flow_log",
                "change": {
                    "after": {
                        "vpc_id": "vpc-12345",
                        "traffic_type": "ALL"
                    }
                }
            },
            {
                "address": "module.vpc.aws_subnet.public[0]",
                "type": "aws_subnet",
                "change": {
                    "after": {
                        "availability_zone": "us-east-1a",
                        "tags": {"Name": "public-a"}
                    }
                }
            },
            {
                "address": "module.vpc.aws_subnet.public[1]",
                "type": "aws_subnet",
                "change": {
                    "after": {
                        "availability_zone": "us-east-1b",
                        "tags": {"Name": "public-b"}
                    }
                }
            }
        ]
    }
}

# -----------------------------------------------------------------
# Test: VPC without flow logs should be denied
# -----------------------------------------------------------------
test_vpc_without_flow_logs_denied {
    deny["VPC 'module.vpc.aws_vpc.this' must have VPC flow logs enabled. Add an aws_flow_log resource."] with input as {
        "resource_changes": [
            {
                "address": "module.vpc.aws_vpc.this",
                "type": "aws_vpc",
                "change": {
                    "after": {
                        "cidr_block": "10.0.0.0/16",
                        "enable_dns_support": true,
                        "enable_dns_hostnames": true,
                        "id": "vpc-12345"
                    }
                }
            }
        ]
    }
}

# -----------------------------------------------------------------
# Test: VPC with /8 CIDR (too large) should be denied
# -----------------------------------------------------------------
test_vpc_cidr_too_large_denied {
    some msg
    deny[msg] with input as {
        "resource_changes": [
            {
                "address": "module.vpc.aws_vpc.this",
                "type": "aws_vpc",
                "change": {
                    "after": {
                        "cidr_block": "10.0.0.0/8",
                        "enable_dns_support": true,
                        "enable_dns_hostnames": true,
                        "id": "vpc-12345"
                    }
                }
            },
            {
                "address": "module.vpc.aws_flow_log.this",
                "type": "aws_flow_log",
                "change": {
                    "after": {
                        "vpc_id": "vpc-12345"
                    }
                }
            }
        ]
    }
}

# -----------------------------------------------------------------
# Test: VPC with only 1 AZ should be denied
# -----------------------------------------------------------------
test_vpc_single_az_denied {
    some msg
    deny[msg] with input as {
        "resource_changes": [
            {
                "address": "module.vpc.aws_subnet.public[0]",
                "type": "aws_subnet",
                "change": {
                    "after": {
                        "availability_zone": "us-east-1a",
                        "tags": {"Name": "public-a"}
                    }
                }
            }
        ]
    }
}
