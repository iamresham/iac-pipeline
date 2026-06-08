# Runbook: Terraform State Lock Conflict

## Severity: Medium

## Symptoms

```
Error: Error acquiring the state lock

Error message: ConditionalCheckFailedException: The conditional request failed
Lock Info:
  ID:        a1b2c3d4-e5f6-7890-abcd-ef1234567890
  Path:      iac-pipeline-state-prod/prod/terraform.tfstate
  Operation: OperationTypePlan
  Who:       user@hostname
  Version:   1.7.5
  Created:   2026-06-08 14:30:00 +0000 UTC
```

## Impact

- No Terraform operations (plan, apply, destroy) can execute on the affected environment
- CI/CD pipeline is blocked for that environment

## Diagnosis

### Step 1: Identify the Lock Holder

```bash
# Check the DynamoDB lock table
aws dynamodb get-item \
  --table-name iac-pipeline-lock-<ENV> \
  --key '{"LockID": {"S": "iac-pipeline-state-<ENV>/<ENV>/terraform.tfstate"}}' \
  --region us-east-1
```

The output will contain:
- `Info.ID` — The lock ID needed for force-unlock
- `Info.Who` — The user/CI runner holding the lock
- `Info.Created` — When the lock was acquired

### Step 2: Determine if Lock is Stale

- If `Created` is recent (< 30 minutes), the operation may still be running
- If `Created` is old (> 30 minutes), the lock is likely stale (process was killed)
- Check if the lock holder (user or CI runner) is still active

### Step 3: Contact Lock Holder

- If a user: Ask them to wait for their operation to finish or cancel it (Ctrl+C)
- If a CI runner: Check the GitHub Actions run status

---

## Resolution

### Option A: Wait for Lock Release (Preferred)

If the operation is still running, wait for it to complete. The lock will be released automatically.

### Option B: Force Unlock (Stale Locks Only)

**WARNING**: Only force-unlock if you are certain the lock holder's process is dead.

```bash
# Force unlock using the Lock ID from the error message
terraform force-unlock <LOCK_ID>

# Example:
terraform force-unlock a1b2c3d4-e5f6-7890-abcd-ef1234567890
```

### Option C: Delete Lock from DynamoDB (Last Resort)

If `terraform force-unlock` fails:

```bash
# Delete the lock entry directly
aws dynamodb delete-item \
  --table-name iac-pipeline-lock-<ENV> \
  --key '{"LockID": {"S": "iac-pipeline-state-<ENV>/<ENV>/terraform.tfstate"}}' \
  --region us-east-1
```

---

## Verification

After resolving the lock:

```bash
# Verify the lock is released
aws dynamodb get-item \
  --table-name iac-pipeline-lock-<ENV> \
  --key '{"LockID": {"S": "iac-pipeline-state-<ENV>/<ENV>/terraform.tfstate"}}' \
  --region us-east-1

# Should return empty result

# Test that terraform can acquire the lock
terraform plan -input=false
```

---

## Prevention

1. **Don't run multiple Terraform operations simultaneously** on the same environment
2. **Use CI/CD for all Terraform operations** — prevents orphaned locks from local terminals
3. **Set timeouts on CI jobs** — prevents indefinite lock holding
4. **Monitor lock age** — Alert if a lock is held for more than 30 minutes

---

## Escalation

If the issue persists after following this runbook:
1. Check AWS CloudTrail for DynamoDB errors
2. Verify IAM permissions for DynamoDB access
3. Contact the platform team lead
