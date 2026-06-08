# Runbook: Disaster Recovery — Rebuild Infrastructure from Scratch

## Severity: Critical

## When to Use

- Complete AWS account compromise
- State file corruption beyond recovery
- Region-wide AWS outage requiring migration
- Accidental deletion of critical resources
- Starting fresh in a new AWS account

## Estimated Time

- Shared infrastructure: 10-15 minutes
- Per environment: 15-30 minutes
- Full rebuild (all environments): 1-2 hours

---

## Prerequisites

- AWS CLI configured with admin access to the target account
- Terraform >= 1.7.5 installed
- Ansible >= 9.0 installed
- SSH key pair available
- Domain name registrar access (for DNS)

---

## Phase 1: Assess and Prepare

### Step 1: Assess Current State

```bash
# Check what resources still exist
aws ec2 describe-instances --filters "Name=tag:Project,Values=iac-pipeline" \
  --query 'Reservations[].Instances[].{Id:InstanceId,State:State.Name,Name:Tags[?Key==`Name`].Value|[0]}'

aws s3 ls | grep iac-pipeline
aws dynamodb list-tables --query 'TableNames[?contains(@, `iac-pipeline`)]'

# Check if state files are recoverable
aws s3api list-object-versions \
  --bucket iac-pipeline-state-prod \
  --prefix prod/terraform.tfstate 2>/dev/null || echo "State bucket not found"
```

### Step 2: Clean Up Orphaned Resources (If Needed)

```bash
# Remove any remaining resources
# WARNING: This destroys everything tagged with the project
aws ec2 describe-instances \
  --filters "Name=tag:Project,Values=iac-pipeline" "Name=instance-state-name,Values=running" \
  --query 'Reservations[].Instances[].InstanceId' \
  --output text | xargs -r aws ec2 terminate-instances --instance-ids

# Clean up security groups, subnets, VPCs (in reverse dependency order)
# Use AWS console for complex dependency chains
```

### Step 3: Prepare State Backends

```bash
# If state buckets don't exist, create them
for env in shared dev staging prod; do
  bash scripts/setup-backend.sh "$env" "us-east-1"
done
```

---

## Phase 2: Rebuild Shared Infrastructure

```bash
cd terraform/shared

# Initialize
terraform init -input=false

# Plan and review
terraform plan -out=tfplan -input=false

# Apply shared infrastructure (state buckets, DNS zone, shared VPC, KMS key)
terraform apply -input=false tfplan

# Record outputs
terraform output -json > ../../shared-outputs.json
cat ../../shared-outputs.json | jq .
```

---

## Phase 3: Build Packer AMI

```bash
cd ../../packer

# Validate template
packer validate webserver.pkr.hcl

# Build AMI
packer build webserver.pkr.hcl

# Get AMI ID from manifest
AMI_ID=$(jq -r '.builds[-1].artifact_id | split(":")[1]' packer-manifest.json)
echo "Built AMI: $AMI_ID"
```

---

## Phase 4: Rebuild Environments (Dev → Staging → Prod)

Repeat for each environment in order:

```bash
for ENV in dev staging prod; do
  echo "=== Rebuilding: $ENV ==="

  cd terraform/environments/$ENV

  # Update AMI ID
  if [ -n "$AMI_ID" ]; then
    sed -i "s/ami_id.*=.*\"\"/ami_id = \"$AMI_ID\"/" terraform.tfvars
  fi

  # Initialize
  terraform init -input=false

  # Plan and review
  terraform plan -out=tfplan -input=false

  # Apply
  terraform apply -input=false tfplan

  # Get outputs
  terraform output -json > ../../../${ENV}-outputs.json

  # Run smoke tests
  cd ../../..
  chmod +x tests/smoke/post-deploy-check.sh
  ./tests/smoke/post-deploy-check.sh $ENV

  echo "=== $ENV rebuild complete ==="
done
```

---

## Phase 5: Configure Servers with Ansible

```bash
cd ansible

# Run full site playbook for each environment
for ENV in dev staging prod; do
  echo "=== Configuring: $ENV ==="

  # Update inventory with actual IPs from Terraform outputs
  # (In production, use dynamic inventory from Terraform outputs)

  # Run provisioning
  ansible-playbook -i inventory/${ENV}.yml playbooks/site.yml

  echo "=== $ENV configuration complete ==="
done
```

---

## Phase 6: DNS Configuration

```bash
# Get nameservers from Terraform output
NAMESERVERS=$(jq -r '.name_servers.value[]' shared-outputs.json)

echo "Update your domain registrar with these nameservers:"
echo "$NAMESERVERS"

# Verify DNS propagation
dig NS iac-pipeline.example.com +short
```

Update your domain registrar's NS records to point to the Route53 nameservers output by Terraform.

---

## Phase 7: Final Verification

```bash
# 1. Run smoke tests for all environments
for ENV in dev staging prod; do
  ./tests/smoke/post-deploy-check.sh $ENV
done

# 2. Run integration tests
TEST_ENV=prod python -m pytest tests/integration/ -v

# 3. Verify monitoring
# - Prometheus targets are up
# - Grafana dashboards are accessible
# - Node exporter metrics are flowing

# 4. Verify SSL certificates
for ENV in dev staging prod; do
  echo | openssl s_client -servername app.${ENV}.example.com -connect app.${ENV}.example.com:443 2>/dev/null | openssl x509 -noout -dates
done

# 5. Verify security
# - Run tfsec
tfsec terraform/

# - Run checkov
checkov -d terraform/

# 6. Verify drift-free state
for ENV in dev staging prod; do
  cd terraform/environments/$ENV
  terraform plan -detailed-exitcode
  # Exit code 0 = no drift
  cd ../../..
done
```

---

## Post-Recovery Checklist

- [ ] All environments deployed and healthy
- [ ] Smoke tests passing for all environments
- [ ] Integration tests passing
- [ ] DNS propagated correctly
- [ ] SSL certificates valid
- [ ] Monitoring agents reporting
- [ ] Security scans clean
- [ ] No infrastructure drift
- [ ] CI/CD pipelines functional (trigger a test PR)
- [ ] Team notified of recovery completion
- [ ] Incident post-mortem scheduled

---

## Recovery Time Objectives

| Scenario | RTO | RPO |
|----------|-----|-----|
| Single environment rebuild | 30 min | 0 (state intact) |
| All environments rebuild | 2 hours | 0 (state intact) |
| Full disaster recovery (new account) | 4 hours | Last state backup |
| Full DR with new AMI build | 5 hours | Last AMI build |

---

## Prevention

1. **Regular DR drills** — Practice this runbook quarterly
2. **State backups** — S3 versioning + cross-region replication
3. **Automated backups** — AWS Backup for EBS volumes and RDS
4. **Document everything** — Keep this runbook updated
5. **Test recovery** — Validate that `terraform apply` from scratch works
