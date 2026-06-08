# Runbook: Rollback Deployment

## Severity: High (Production) / Medium (Dev/Staging)

## Symptoms

- Application errors after Terraform apply
- Infrastructure in unexpected state
- Failed health checks after deployment
- Performance degradation after changes

## Impact

- Service degradation or outage (production)
- Failed deployments blocking the pipeline
- Inconsistent infrastructure state

---

## Rollback Strategies

### Strategy 1: Git Revert (Fastest — Recommended)

Best for: Recent bad merges, when the previous state was known-good.

```bash
# 1. Identify the bad merge commit
git log --oneline -10

# 2. Revert the merge
git revert -m 1 <merge-commit-sha>

# 3. Push the revert
git push origin main

# 4. CI/CD will automatically deploy the reverted state
#    - Dev deploys first (auto)
#    - Staging follows (auto)
#    - Production requires manual approval

# 5. Verify each environment after deploy
./tests/smoke/post-deploy-check.sh dev
./tests/smoke/post-deploy-check.sh staging
./tests/smoke/post-deploy-check.sh prod
```

**Estimated Time**: 5-10 minutes (depending on environment)

---

### Strategy 2: Terraform State Rollback

Best for: When the state file was corrupted or an apply partially failed.

```bash
# 1. List available state versions
aws s3api list-object-versions \
  --bucket iac-pipeline-state-<ENV> \
  --prefix <ENV>/terraform.tfstate \
  --query 'sort_by(Versions, &LastModified)[-5:]' \
  --output table

# 2. Download the previous good state
aws s3api get-object \
  --bucket iac-pipeline-state-<ENV> \
  --key <ENV>/terraform.tfstate \
  --version-id <GOOD_VERSION_ID> \
  previous-good.tfstate

# 3. Review the previous state
terraform state pull > current.tfstate
diff <(jq -r '.resources[].type' current.tfstate | sort) \
     <(jq -r '.resources[].type' previous-good.tfstate | sort)

# 4. Push the previous state
terraform state push previous-good.tfstate

# 5. Apply to match the previous state
terraform plan  # Should show changes to revert
terraform apply

# 6. Verify
./tests/smoke/post-deploy-check.sh <ENV>
```

**Estimated Time**: 10-15 minutes

---

### Strategy 3: AMI Rollback (Compute Only)

Best for: Bad Packer AMI causing application issues.

```bash
# 1. List available AMIs (sorted by date, newest first)
aws ec2 describe-images \
  --owners self \
  --filters "Name=tag:Project,Values=iac-pipeline" \
  --query 'sort_by(Images, &CreationDate)[-5:].{Name:Name,Id:ImageId,Date:CreationDate}' \
  --output table

# 2. Update terraform.tfvars with the previous AMI
sed -i 's/ami_id = "ami-NEW"/ami_id = "ami-PREVIOUS"/' terraform.tfvars

# 3. Apply the AMI change
terraform plan -target=module.webserver
terraform apply -target=module.webserver

# 4. Verify new instances are healthy
./tests/smoke/post-deploy-check.sh <ENV>

# 5. Commit the AMI rollback
git add terraform.tfvars
git commit -m "rollback: revert to previous AMI ami-PREVIOUS"
git push
```

**Estimated Time**: 10-20 minutes (includes instance launch time)

---

### Strategy 4: Targeted Resource Rollback

Best for: A specific resource was misconfigured.

```bash
# 1. Identify the problematic resource
terraform state list | grep <resource_type>

# 2. Taint the resource to force recreation
terraform taint module.webserver.aws_instance.this

# 3. Apply to recreate just that resource
terraform plan -target=module.webserver
terraform apply -target=module.webserver
```

**Estimated Time**: 5-10 minutes

---

## Verification After Rollback

Run these checks after any rollback:

```bash
# 1. Verify infrastructure matches declared state
terraform plan  # Should show "No changes"

# 2. Run smoke tests
./tests/smoke/post-deploy-check.sh <ENV>

# 3. Check application health
curl -s https://app.<ENV>.example.com/health | jq .

# 4. Verify monitoring
# - Check Prometheus targets are up
# - Check Grafana dashboards
# - Check Alertmanager has no firing alerts

# 5. Review logs
ssh deploy@<host> "tail -100 /var/log/web-app/error.log"
ssh deploy@<host> "tail -100 /var/log/nginx/error.log"
```

---

## Communication

During a rollback:

1. **Notify the team** — Post in the incident channel (#incidents)
2. **Create an incident issue** — `gh issue create --label incident,priority/critical`
3. **Update status page** — If production is affected
4. **Post-mortem** — Schedule within 48 hours of resolution

---

## Prevention

1. **Always review `terraform plan` output** before applying
2. **Use dev/staging as promotion gates** — Issues should be caught before production
3. **Keep AMI builds immutable** — Never modify running AMIs
4. **Tag all resources** — Makes identification during incidents faster
5. **Run smoke tests in CI** — Catches issues immediately after deploy
