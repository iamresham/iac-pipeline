## Description

<!-- Provide a clear description of what this PR does -->

## Type of Change

- [ ] New infrastructure resource
- [ ] Infrastructure modification
- [ ] Infrastructure removal
- [ ] Bug fix (non-breaking change)
- [ ] Policy change
- [ ] Documentation update
- [ ] CI/CD pipeline change

## Environments Affected

- [ ] Dev
- [ ] Staging
- [ ] Production

## Checklist

### Code Quality
- [ ] `terraform fmt` has been run on all modified files
- [ ] `tflint` passes with no errors
- [ ] `ansible-lint` passes (if Ansible changes)
- [ ] All new variables have `description`, `type`, and appropriate `validation` blocks
- [ ] All new resources have required tags (Environment, Project, Owner, ManagedBy)

### Planning & Review
- [ ] `terraform plan` has been reviewed and output is attached below
- [ ] Plan shows only expected changes (no unintended destruction)
- [ ] `infracost` cost estimate has been reviewed
- [ ] OPA/Conftest policy checks pass

### Security
- [ ] No secrets or credentials are committed
- [ ] Security groups follow least-privilege principle
- [ ] S3 buckets have encryption and public access blocked
- [ ] `tfsec` and `checkov` scans pass

### Testing
- [ ] Changes tested in dev environment first
- [ ] Smoke tests pass after apply (if applicable)
- [ ] Integration tests updated (if applicable)

### Documentation
- [ ] README updated (if architecture changes)
- [ ] Runbooks updated (if new procedures needed)
- [ ] ARCHITECTURE.md updated (if design decisions change)

## Terraform Plan Output

<details>
<summary>Click to expand plan output</summary>

```
Paste terraform plan output here
```

</details>

## Cost Impact

| Environment | Current Monthly | New Monthly | Change |
|-------------|----------------|-------------|--------|
| Dev         |                |             |        |
| Staging     |                |             |        |
| Prod        |                |             |        |

## Rollback Plan

<!-- Describe how to roll back this change if something goes wrong -->

## Screenshots / Additional Context

<!-- Add any screenshots, diagrams, or context that helps reviewers -->
