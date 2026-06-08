# Environment Promotion Guide

This document describes the promotion flow from dev through staging to production, including approval gates and rollback procedures.

---

## Promotion Flow

```
Developer Feature Branch
        │
        ▼
  Pull Request to main
        │
        ├── CI Pipeline (terraform-ci.yml)
        │   ├── Format check (terraform fmt)
        │   ├── Lint (tflint)
        │   ├── Security scan (tfsec, checkov, trivy)
        │   ├── Policy check (conftest/OPA)
        │   ├── Plan (terraform plan)
        │   └── Cost estimate (infracost)
        │
        ├── Code Review
        │   ├── CODEOWNERS auto-assignment
        │   ├── Plan review by senior engineer
        │   └── Cost impact approval
        │
        ▼
  Merge to main
        │
        ├── Dev Deploy (auto, terraform-cd-dev.yml)
        │   ├── terraform apply
        │   ├── Smoke tests
        │   └── Verify deployment
        │
        ├── Staging Deploy (auto, terraform-cd-staging.yml)
        │   ├── terraform apply
        │   ├── Smoke tests
        │   ├── Integration tests
        │   └── Ansible configuration check
        │
        └── Production Deploy (manual, terraform-cd-prod.yml)
            ├── Pre-flight validation
            ├── Security scan
            ├── Manual approval gate
            ├── terraform apply
            ├── Post-deploy verification
            └── Integration tests
```

---

## Environment Characteristics

| Aspect | Dev | Staging | Production |
|--------|-----|---------|------------|
| **Purpose** | Feature validation | Pre-production testing | Live traffic |
| **Instance Type** | t3.micro | t3.medium | t3.large |
| **AZs** | 1-2 | 2 | 3 |
| **ASG Min** | 1 | 2 | 3 |
| **Data Retention** | 30 days | 90 days | 365 days |
| **Flow Log Retention** | 7 days | 14 days | 90 days |
| **Deploy Trigger** | Auto (on merge) | Auto (after dev passes) | Manual approval |
| **Rollback SLA** | 15 minutes | 15 minutes | 5 minutes |
| **Monthly Budget** | ~$100 | ~$500 | ~$2,000 |

---

## Approval Gates

### Dev Environment
- **No approval required** — Auto-deploys on merge to main
- Smoke tests must pass before staging proceeds

### Staging Environment
- **No approval required** — Auto-deploys after dev succeeds
- Integration tests must pass before production can proceed
- Ansible playbook syntax must be valid

### Production Environment
- **Manual approval required** via GitHub Environment protection rules
- All CI checks must pass (format, lint, security, policy)
- Plan output must be reviewed by a team lead
- Cost impact must be within budget thresholds
- At least 2 code review approvals required

---

## Promotion Procedures

### Standard Promotion (Feature Branch → All Environments)

```bash
# 1. Create feature branch
git checkout -b feat/new-feature

# 2. Make changes and commit
git add .
git commit -m "feat: add new feature"

# 3. Push and create PR
git push -u origin feat/new-feature
gh pr create --title "feat: add new feature" --body "..."

# 4. CI runs automatically, review plan output in PR comments
# 5. Get approvals from CODEOWNERS
# 6. Merge PR
gh pr merge --squash

# 7. Dev deploys automatically
# 8. Staging deploys automatically after dev passes
# 9. Approve production deployment in GitHub Actions
```

### Hotfix Promotion (Bypass Dev for Critical Fixes)

```bash
# For critical production issues, use the hotfix workflow:
git checkout main
git checkout -b hotfix/critical-fix

# Make minimal, targeted changes
git commit -m "fix: critical production fix"
git push -u origin hotfix/critical-fix

# Create PR with "hotfix" label
gh pr create --title "hotfix: critical fix" --label hotfix

# After merge, manually trigger production deploy
gh workflow run terraform-cd-prod.yml -f confirm=deploy-prod
```

---

## Rollback Procedures

### Terraform State Rollback

```bash
# View state version history (S3 versioning)
aws s3api list-object-versions \
  --bucket iac-pipeline-state-prod \
  --prefix prod/terraform.tfstate

# Download previous state version
aws s3api get-object \
  --bucket iac-pipeline-state-prod \
  --key prod/terraform.tfstate \
  --version-id <VERSION_ID> \
  previous-state.tfstate

# Push previous state
terraform state push previous-state.tfstate

# Apply to match previous state
terraform apply
```

### AMI Rollback

```bash
# List available AMIs
aws ec2 describe-images \
  --owners self \
  --filters "Name=tag:Project,Values=iac-pipeline" \
  --query 'sort_by(Images, &CreationDate)[-5:]' \
  --output table

# Update terraform.tfvars with previous AMI
echo 'ami_id = "ami-previous"' >> terraform.tfvars

# Apply AMI change
terraform apply -target=module.webserver
```

### Fast Rollback (Emergency)

```bash
# 1. Revert the merge commit
git revert <merge-commit-sha>
git push

# 2. CI/CD will automatically deploy the reverted state
# 3. Verify all environments are healthy
```

---

## Monitoring & Verification

After each promotion, verify:

1. **Infrastructure health** — `terraform output` shows expected values
2. **Application health** — Smoke tests pass (`tests/smoke/post-deploy-check.sh`)
3. **SSL certificates** — Valid and not expiring soon
4. **Monitoring** — Prometheus targets are up, Grafana dashboards show green
5. **Logs** — No errors in application or NGINX logs
6. **Cost** — Infracost report within budget

---

## Environment Variables

Each environment uses separate AWS credentials stored as GitHub secrets:

| Secret | Used By |
|--------|---------|
| `AWS_ACCESS_KEY_ID` | All environments |
| `AWS_SECRET_ACCESS_KEY` | All environments |
| `INFRACOST_API_KEY` | CI pipeline |
| `ANSIBLE_VAULT_PASSWORD` | Ansible playbooks |
