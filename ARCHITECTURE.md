# Architecture & Design Decisions

This document captures the architectural decisions, trade-offs, and rationale behind the Infrastructure as Code pipeline design.

---

## Table of Contents

- [Terraform Module Structure](#terraform-module-structure)
- [State Management Strategy](#state-management-strategy)
- [Why Ansible Over Chef/Puppet](#why-ansible-over-chefpuppet)
- [CI/CD Stage Design](#cicd-stage-design)
- [OPA Policy Approach](#opa-policy-approach)
- [Cost Management Strategy](#cost-management-strategy)
- [Networking Design](#networking-design)
- [Security Architecture](#security-architecture)
- [Testing Strategy](#testing-strategy)
- [Immutable Infrastructure with Packer](#immutable-infrastructure-with-packer)

---

## Terraform Module Structure

### Decision: Composable modules over monolithic configurations

```
terraform/
├── modules/          # Reusable, environment-agnostic modules
│   ├── vpc/          # Network primitive
│   ├── compute/      # Instance/ASG primitive
│   ├── security-group/
│   ├── s3/
│   └── dns/
├── environments/     # Environment-specific composition
│   ├── dev/
│   ├── staging/
│   └── prod/
└── shared/           # Cross-environment shared resources
```

### Rationale

- **Separation of concerns**: Modules define *what* to create; environments define *how* to configure them. A VPC module doesn't know if it's dev or prod — the environment root module decides CIDR ranges, AZ counts, and instance sizes.
- **Reusability**: The same `vpc` module is called from dev, staging, and prod with different variable values. No code duplication.
- **Blast radius control**: Each environment has its own state file. A failed `terraform apply` in dev cannot corrupt production state.
- **Independent evolution**: Modules can be versioned and updated independently. Staging can adopt a new module version before production.
- **Team ownership**: Platform team owns modules; application teams compose them in their environments.

### Module Design Principles

1. **No provider configuration in modules** — Providers are configured in root modules and passed implicitly. This allows module reuse across different AWS accounts/regions.
2. **Variables with validation** — All module inputs use `variable` blocks with `type`, `description`, and `validation` rules.
3. **Meaningful outputs** — Modules export IDs, ARNs, and attributes needed by other modules or Ansible.
4. **Tagging enforcement** — All resources accept a `tags` variable and merge it with module-specific tags.

### Alternative Considered: Terragrunt

Terragrunt was considered for DRY configuration across environments. While it reduces duplication, it introduces a wrapper dependency and adds complexity for team members unfamiliar with the tool. We chose native Terraform with a clear module structure, accepting some repetition in environment `main.tf` files for the sake of simplicity and onboarding speed.

---

## State Management Strategy

### Decision: S3 remote backend with DynamoDB locking, per-environment state files

```
┌─────────────────────────────────────────────────┐
│              S3 State Buckets                    │
│                                                  │
│  iac-shared-infra          (shared resources)    │
│  iac-state-dev             (dev environment)     │
│  iac-state-staging         (staging environment) │
│  iac-state-prod            (prod environment)    │
│                                                  │
│  Versioning: ENABLED on all buckets              │
│  Encryption: SSE-S3                              │
│  Public Access: BLOCKED                          │
└─────────────────────────────────────────────────┘
         │
         │ Locking
         ▼
┌─────────────────────────────────────────────────┐
│           DynamoDB Lock Tables                   │
│                                                  │
│  iac-lock-shared          (shared lock)          │
│  iac-lock-dev             (dev lock)             │
│  iac-lock-staging         (staging lock)         │
│  iac-lock-prod            (prod lock)            │
│                                                  │
│  Partition Key: LockID (String)                  │
│  Billing: Pay-per-request                        │
└─────────────────────────────────────────────────┘
```

### Rationale

- **Isolation**: Each environment has its own state bucket. An accidental `terraform destroy` in dev cannot touch production state.
- **Locking**: DynamoDB prevents concurrent modifications. Two engineers running `terraform apply` simultaneously will see a lock conflict instead of corrupting state.
- **Versioning**: S3 versioning allows state recovery. If state is corrupted, a previous version can be restored.
- **Encryption at rest**: All state files contain sensitive data (passwords, keys). SSE-S3 encryption ensures protection without managing KMS keys.

### State File Organization

```
s3://iac-state-dev/
├── env:/dev/
│   └── terraform.tfstate     # Single state for entire dev env
```

We use a single state file per environment rather than per-module. This simplifies dependency management (VPC outputs feed directly into compute inputs) at the cost of slower plan/apply times for large environments. For our scale (~50 resources per environment), this trade-off is acceptable.

### Alternative Considered: Terraform Cloud

Terraform Cloud provides remote execution, state management, and a UI. However, it introduces a SaaS dependency, per-user costs, and requires rearchitecting the CI/CD pipeline. We chose S3+DynamoDB for full control and zero recurring costs beyond AWS storage.

---

## Why Ansible Over Chef/Puppet

### Decision: Ansible for configuration management

| Criterion | Ansible | Chef | Puppet |
|-----------|---------|------|--------|
| **Agent required** | No (agentless SSH) | Yes | Yes |
| **Language** | YAML | Ruby DSL | Puppet DSL |
| **Learning curve** | Low | Medium-High | Medium-High |
| **Idempotent** | Yes (with proper modules) | Yes | Yes |
| **Push model** | Yes (native) | Pull (chef-client) | Pull (puppet-agent) |
| **Infrastructure** | Zero (uses SSH) | Chef Server required | Puppet Master required |
| **Ad-hoc commands** | Native | Limited | Limited |

### Rationale

1. **Agentless**: No agent to install, configure, or maintain on target servers. Ansible uses SSH, which is already available on all EC2 instances.
2. **YAML-based**: Playbooks are readable by anyone on the team, including developers who aren't infrastructure specialists. No Ruby or custom DSL to learn.
3. **Push model**: Changes are applied immediately when the playbook runs, not waiting for the next agent check-in. This aligns with our CI/CD pipeline model.
4. **Lightweight infrastructure**: No Chef Server or Puppet Master to deploy and maintain. Ansible runs from the CI/CD runner or a bastion host.
5. **Ecosystem**: Extensive module library for AWS, Docker, systemd, and common server tasks.

### How Ansible Integrates with Terraform

```
Terraform provisions infrastructure
        │
        ▼
terraform output -json > inventory_generated.json
        │
        ▼
Ansible reads dynamic inventory
        │
        ▼
ansible-playbook site.yml
  ├── common (users, SSH, NTP, hardening)
  ├── webserver (NGINX, app deployment)
  └── monitoring (agents, dashboards)
```

Terraform creates the infrastructure and outputs connection details. Ansible consumes these via inventory files (or dynamic inventory scripts) to configure the provisioned servers.

---

## CI/CD Stage Design

### Decision: Multi-stage pipeline with fail-fast and promotion gates

```
PR Pipeline (on pull request):
  ┌──────────┐   ┌──────────┐   ┌───────────┐   ┌──────────┐
  │ Lint &   │──▶│ Security │──▶│ Policy    │──▶│ Plan &   │
  │ Format   │   │ Scan     │   │ Check     │   │ Cost     │
  └──────────┘   └──────────┘   └───────────┘   └──────────┘
   (2 min)         (3 min)        (1 min)         (2 min)

CD Pipeline (on merge to main):
  ┌──────┐   ┌─────────┐   ┌──────────┐   ┌──────────┐   ┌──────────┐
  │ Dev  │──▶│ Smoke   │──▶│ Staging  │──▶│Integration──▶│ Prod    │
  │Apply │   │ Tests   │   │ Apply    │   │ Tests    │   │ (manual)│
  └──────┘   └─────────┘   └──────────┘   └──────────┘   └──────────┘
   (3 min)     (1 min)       (3 min)        (5 min)       (approval)
```

### Stage Breakdown

#### PR Pipeline (terraform-ci.yml)

1. **Format & Lint** (2 min): `terraform fmt -check`, `tflint`, `ansible-lint`
   - Fail fast on style issues before consuming expensive scan resources
2. **Security Scan** (3 min): `tfsec`, `checkov`, `trivy`
   - Parallel execution of all three scanners
3. **Policy Check** (1 min): `conftest test`
   - OPA policies evaluated against the Terraform plan JSON
4. **Plan & Cost** (2 min): `terraform plan`, `infracost breakdown`
   - Plan output and cost diff posted as PR comment

#### CD Pipeline (terraform-cd-{env}.yml)

1. **Dev** (auto): Apply immediately on merge to main
2. **Smoke Tests** (auto): Verify basic connectivity and health
3. **Staging** (auto): Apply to staging if smoke tests pass
4. **Integration Tests** (auto): Full integration test suite
5. **Production** (manual): Requires explicit approval from a team lead

### Design Principles

- **Fail fast**: Cheapest/fastest checks run first. A formatting error should not wait for a 5-minute security scan.
- **Shift left**: Security and policy checks happen on PR, not after merge.
- **Progressive promotion**: Each environment acts as a gate for the next. Code must prove itself in dev before reaching staging, and in staging before reaching production.
- **Human-in-the-loop for production**: Production deployment always requires manual approval, regardless of test results.

---

## OPA Policy Approach

### Decision: OPA/Conftest for policy-as-code with Rego policies

### Policy Organization

```
policies/terraform/
├── vpc.rego          # Network policies
├── compute.rego      # Instance policies
├── storage.rego      # S3 policies
├── security.rego     # Security group policies
├── tagging.rego      # Tagging standards
└── test/
    ├── vpc_test.rego
    └── storage_test.rego
```

### Policy Design Principles

1. **Deny by default**: Policies use `deny` rules. Resources that don't match any deny rule are allowed.
2. **Specific error messages**: Each deny rule produces a human-readable message explaining what's wrong and how to fix it.
3. **Testable**: Every policy has corresponding unit tests in the `test/` directory.
4. **Layered**: Multiple policies can apply to the same resource. A VPC is checked by `vpc.rego` AND `tagging.rego`.

### Policy Example

```rego
package terraform.vpc

deny[msg] {
    resource := input.resource_changes[_]
    resource.type == "aws_vpc"
    resource.change.after.enable_flow_log == false
    msg := sprintf("VPC '%s' must have flow logs enabled", [resource.name])
}
```

### Integration with CI/CD

1. `terraform plan -json` generates the plan in JSON format
2. `conftest test plan.json --policy policies/terraform/` evaluates all policies
3. If any `deny` rule fires, the pipeline fails and the PR cannot merge
4. Policy results are included in the PR comment

### Alternative Considered: AWS Config Rules

AWS Config Rules can enforce policies on live resources. However, they detect violations *after* deployment. OPA policies catch issues at the PR stage, before infrastructure is modified. We use both: OPA for prevention, AWS Config for detection.

---

## Cost Management Strategy

### Decision: Infracost for PR-level cost estimation

### How It Works

1. On each PR, `infracost breakdown` calculates the monthly cost of the planned infrastructure
2. `infracost diff` compares the PR cost against the current state
3. Results are posted as a PR comment showing:
   - Total monthly cost
   - Cost change (increase/decrease)
   - Per-resource cost breakdown

### Cost Controls

- **Budget alerts**: AWS Budgets configured per environment (dev: $100/mo, staging: $500/mo, prod: $2000/mo)
- **Infracost API token**: Stored as GitHub secret, never in code
- **Cost anomaly detection**: AWS Cost Anomaly Detection enabled for unexpected spikes
- **Right-sizing**: Dev uses t3.micro, staging uses t3.medium, prod uses t3.large
- **Lifecycle rules**: S3 objects transition to Glacier after 90 days, expire after 365 days
- **Scheduled scaling**: Non-prod instances can be scaled down outside business hours

---

## Networking Design

### VPC Architecture

```
VPC: 10.0.0.0/16
├── Public Subnet A:  10.0.1.0/24  (us-east-1a)  — ALB, NAT Gateway
├── Public Subnet B:  10.0.2.0/24  (us-east-1b)  — ALB, NAT Gateway (prod only)
├── Private Subnet A: 10.0.10.0/24 (us-east-1a)  — EC2 instances
├── Private Subnet B: 10.0.11.0/24 (us-east-1b)  — EC2 instances (staging/prod)
└── Data Subnet A:    10.0.20.0/24 (us-east-1a)  — RDS (future)
```

### Design Decisions

- **/16 CIDR**: Provides 65,536 addresses, sufficient for all environments
- **Public/Private split**: Application instances in private subnets, accessible only through ALB or bastion
- **NAT Gateway**: Private instances access the internet through NAT for package updates. In dev, a single NAT gateway. In prod, one per AZ for HA.
- **VPC Flow Logs**: All traffic logged to CloudWatch for security analysis

---

## Security Architecture

### Defense in Depth

```
Layer 1: Network
  ├── VPC with private subnets
  ├── Security groups (stateful firewall)
  ├── NACLs (stateless, subnet-level)
  └── VPC Flow Logs

Layer 2: Instance
  ├── CIS-hardened AMIs (Packer)
  ├── SSH key-only authentication
  ├── fail2ban for brute-force protection
  └── Automatic security updates

Layer 3: Application
  ├── NGINX as reverse proxy
  ├── TLS termination at ALB
  └── Security headers (HSTS, X-Frame-Options, etc.)

Layer 4: Pipeline
  ├── OPA policy enforcement
  ├── tfsec / checkov / trivy scanning
  ├── Secrets in GitHub Actions secrets
  └── Ansible Vault for sensitive config
```

---

## Testing Strategy

### Testing Pyramid

```
         ┌───────────┐
         │  E2E /    │  ← Post-deploy smoke tests (shell)
         │  Smoke    │     Verify live infrastructure
         ├───────────┤
         │Integration│  ← pytest integration tests
         │  Tests    │     Verify application behavior
         ├───────────┤
         │  Policy   │  ← OPA/Conftest unit tests
         │  Tests    │     Verify policy logic
         ├───────────┤
         │  Static   │  ← tflint, tfsec, checkov
         │  Analysis │     Verify code quality
         └───────────┘
```

### Test Locations

- **Static analysis**: Runs in CI pipeline (tfsec, checkov, tflint)
- **Policy tests**: `policies/terraform/test/*.rego`
- **Integration tests**: `tests/integration/test_webserver.py`
- **Smoke tests**: `tests/smoke/post-deploy-check.sh`
- **Terratest** (future): `tests/terratest/*_test.go`

---

## Immutable Infrastructure with Packer

### Decision: Pre-baked AMIs over runtime configuration

Packer builds AMIs with:
- Hardened OS (CIS benchmarks)
- Pre-installed NGINX
- Monitoring agents
- Common tools and utilities

### Benefits

1. **Consistency**: Every instance starts from the same known-good image
2. **Speed**: No waiting for package installation during deployment
3. **Reliability**: Package installation failures happen during image build, not during deployment
4. **Rollback**: Revert to a previous AMI ID in Terraform variables

### AMI Build Flow

```
Packer build triggers
    │
    ├── Launch base Ubuntu 22.04 AMI
    ├── Run install-base.sh (packages, sysctl, users)
    ├── Run install-nginx.sh (NGINX from official repo)
    ├── Run cleanup.sh (cache cleanup, disk zeroing)
    ├── Create AMI snapshot
    └── Tag AMI with version and timestamp
```

The resulting AMI ID is passed to Terraform as a variable for the compute module.
