# State Management Guide

This document covers remote state configuration, locking, state operations, and import procedures.

---

## Remote State Architecture

```
┌──────────────────────────────────────────────────────┐
│                    S3 State Buckets                    │
│                                                       │
│  iac-pipeline-state-shared   (shared infrastructure)  │
│  iac-pipeline-state-dev      (dev environment)        │
│  iac-pipeline-state-staging  (staging environment)    │
│  iac-pipeline-state-prod     (prod environment)       │
│                                                       │
│  Versioning:  ENABLED                                 │
│  Encryption:  SSE-S3 (AES256)                         │
│  Public:      BLOCKED                                 │
└──────────────────────────────────────────────────────┘
         │
         │ Locking via DynamoDB
         ▼
┌──────────────────────────────────────────────────────┐
│                 DynamoDB Lock Tables                   │
│                                                       │
│  iac-pipeline-lock-shared                            │
│  iac-pipeline-lock-dev                               │
│  iac-pipeline-lock-staging                           │
│  iac-pipeline-lock-prod                              │
│                                                       │
│  Partition Key: LockID (String)                       │
│  Billing:       Pay-per-request                       │
│  PITR:          Enabled                               │
└──────────────────────────────────────────────────────┘
```

---

## State File Organization

Each environment has a single state file containing all resources:

```
s3://iac-pipeline-state-dev/
├── dev/
│   └── terraform.tfstate          # All dev resources
│
s3://iac-pipeline-state-staging/
├── staging/
│   └── terraform.tfstate          # All staging resources
│
s3://iac-pipeline-state-prod/
├── prod/
│   └── terraform.tfstate          # All prod resources
│
s3://iac-pipeline-state-shared/
├── shared/
│   └── terraform.tfstate          # Shared state bucket, DNS, VPC
```

### Why Single State Per Environment

- **Dependency management**: VPC outputs feed directly into compute inputs within the same plan
- **Simplicity**: One `terraform apply` updates all resources consistently
- **Acceptable trade-off**: For ~50 resources per environment, plan/apply time is under 2 minutes

---

## Common State Operations

### View State

```bash
# List all resources in state
terraform state list

# Show details of a specific resource
terraform state show module.vpc.aws_vpc.this

# Show resource count
terraform state list | wc -l
```

### Pull/Push State

```bash
# Download current state
terraform state pull > current.tfstate

# Upload modified state (CAREFUL - can corrupt state)
terraform state push current.tfstate

# Force push (overrides lock - USE WITH CAUTION)
terraform state push -force current.tfstate
```

### Move Resources

```bash
# Move a resource to a new address (e.g., into a module)
terraform state mv 'aws_instance.web' 'module.webserver.aws_instance.this'

# Move between modules
terraform state mv 'module.old.aws_s3_bucket.assets' 'module.app_assets.aws_s3_bucket.this'
```

### Remove from State

```bash
# Remove a resource from state (does NOT destroy the resource)
terraform state rm 'aws_instance.legacy'

# Remove all resources matching a pattern
terraform state list | grep 'legacy' | xargs -I {} terraform state rm {}
```

---

## Import Procedures

### Import Existing Resources

```bash
# Import an existing VPC
terraform import module.vpc.aws_vpc.this vpc-0123456789abcdef0

# Import an existing EC2 instance
terraform import module.webserver.aws_instance.this i-0123456789abcdef0

# Import an existing S3 bucket
terraform import module.app_assets.aws_s3_bucket.this my-existing-bucket

# Import an existing security group
terraform import module.web_sg.aws_security_group.this sg-0123456789abcdef0
```

### Import Workflow

1. Write the Terraform resource configuration
2. Run `terraform import` with the resource address and AWS ID
3. Run `terraform plan` to verify the imported state matches the configuration
4. Resolve any differences by updating the Terraform code
5. Run `terraform apply` to align the actual resource with the declared configuration

---

## State Locking

### How Locking Works

When `terraform apply` or `terraform plan` runs:
1. A lock entry is created in DynamoDB with a unique `LockID`
2. Other Terraform operations see the lock and fail with an error
3. When the operation completes, the lock is released

### Lock Conflict Resolution

See [runbooks/state-lock-conflict.md](runbooks/state-lock-conflict.md) for detailed steps.

```bash
# View current lock
aws dynamodb get-item \
  --table-name iac-pipeline-lock-prod \
  --key '{"LockID": {"S": "iac-pipeline-state-prod/prod/terraform.tfstate"}}'

# Force unlock (only if the lock holder is confirmed dead)
terraform force-unlock <LOCK_ID>
```

---

## State Recovery

### Recover from S3 Versioning

```bash
# List state file versions
aws s3api list-object-versions \
  --bucket iac-pipeline-state-prod \
  --prefix prod/terraform.tfstate \
  --query 'Versions[*].[VersionId,LastModified,Size]' \
  --output table

# Download a specific version
aws s3api get-object \
  --bucket iac-pipeline-state-prod \
  --key prod/terraform.tfstate \
  --version-id <VERSION_ID> \
  recovered-state.tfstate

# Push recovered state
terraform state push recovered-state.tfstate
```

### Emergency State Recovery

If state is completely corrupted:

1. Export resource list from AWS directly:
   ```bash
   aws ec2 describe-instances --filters "Name=tag:Project,Values=iac-pipeline"
   ```

2. Create a new empty state:
   ```bash
   terraform state rm $(terraform state list)
   ```

3. Re-import all resources:
   ```bash
   terraform import module.vpc.aws_vpc.this vpc-xxx
   # ... import each resource
   ```

4. Verify with `terraform plan` (should show no changes)

---

## Best Practices

1. **Never edit state files manually** — Use `terraform state` commands
2. **Always use remote state** — Local state files are not backed up or locked
3. **Enable S3 versioning** — Allows state recovery from previous versions
4. **Use DynamoDB locking** — Prevents concurrent modifications
5. **Review plan before apply** — Check for unintended destruction
6. **Backup before major changes** — `terraform state pull > backup.tfstate`
7. **Use `terraform import` over manual editing** — Maintains state integrity
8. **Separate state per environment** — Limits blast radius of state corruption
