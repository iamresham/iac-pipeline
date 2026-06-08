# Infrastructure as Code Pipeline

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Terraform](https://img.shields.io/badge/Terraform-1.7+-623CE4?logo=terraform)](https://www.terraform.io/)
[![Ansible](https://img.shields.io/badge/Ansible-9.0+-EE0000?logo=ansible)](https://www.ansible.com/)
[![CI](https://github.com/themilton/iac-pipeline/actions/workflows/terraform-ci.yml/badge.svg)](https://github.com/themilton/iac-pipeline/actions)

A production-grade Infrastructure as Code pipeline that provisions AWS cloud infrastructure with Terraform, configures servers with Ansible, and automates everything through GitHub Actions CI/CD. Features multi-environment workflows, policy-as-code enforcement, infrastructure testing, cost estimation, and drift detection.

---

## Table of Contents

- [Architecture](#architecture)
- [Tech Stack](#tech-stack)
- [Features](#features)
- [Prerequisites](#prerequisites)
- [Quick Start](#quick-start)
- [Pipeline Workflow](#pipeline-workflow)
- [Environment Promotion](#environment-promotion)
- [Directory Structure](#directory-structure)
- [Policy as Code](#policy-as-code)
- [Cost Management](#cost-management)
- [Drift Detection](#drift-detection)
- [Troubleshooting](#troubleshooting)
- [Security](#security)
- [Future Improvements](#future-improvements)
- [Resume Bullet Points](#resume-bullet-points)
- [License](#license)

---

## Architecture

### CI/CD Pipeline Flow

```mermaid
flowchart TD
    subgraph Developer["Developer Workflow"]
        A[Developer pushes branch] --> B[Open Pull Request]
    end

    subgraph CI["Continuous Integration"]
        B --> C{Code Quality}
        C -->|terraform fmt| D[Format Check]
        C -->|tflint| E[Lint Check]
        C -->|ansible-lint| F[Ansible Lint]
        C -->|editorconfig| G[Editor Config]
        D --> H{Security Scan}
        E --> H
        F --> H
        G --> H
        H -->|tfsec| I[Static Analysis]
        H -->|checkov| J[Policy Scan]
        H -->|trivy| K[Vulnerability Scan]
        I --> L{Policy Check}
        J --> L
        K --> L
        L -->|conftest| M[OPA Policy Eval]
        M --> N[Terraform Plan]
        N --> O[Infracost Estimate]
        O --> P[Post Plan as PR Comment]
        P --> Q{Review & Approve}
    end

    subgraph CD["Continuous Deployment"]
        Q -->|Merge to main| R[Deploy to Dev]
        R --> S[Run Smoke Tests]
        S -->|Pass| T[Deploy to Staging]
        S -->|Fail| U[Rollback Dev]
        T --> V[Run Integration Tests]
        V -->|Pass| W{Manual Approval}
        V -->|Fail| X[Rollback Staging]
        W -->|Approved| Y[Deploy to Prod]
        W -->|Rejected| Z[Rollback Staging]
        Y --> AA[Post-Deploy Verification]
    end

    subgraph Monitoring["Continuous Monitoring"]
        BB[Nightly Drift Detection] --> CC{Drift Found?}
        CC -->|Yes| DD[Alert & Report]
        CC -->|No| EE[All Clear]
    end

    style Developer fill:#e1f5fe
    style CI fill:#fff3e0
    style CD fill:#e8f5e9
    style Monitoring fill:#fce4ec
```

### Infrastructure Architecture

```mermaid
flowchart LR
    subgraph AWS["AWS Cloud"]
        subgraph VPC["VPC (10.0.0.0/16)"]
            subgraph PublicSubnets["Public Subnets"]
                ALB[Application Load Balancer]
                NAT[NAT Gateway]
            end
            subgraph PrivateSubnets["Private Subnets"]
                EC2_1[EC2 Instance AZ-a]
                EC2_2[EC2 Instance AZ-b]
                RDS[(RDS / DynamoDB)]
            end
        end
        S3[S3 State Bucket]
        DynamoDB[DynamoDB Lock Table]
        Route53[Route 53 DNS]
        ACM[ACM Certificates]
    end

    Internet((Internet)) --> Route53
    Route53 --> ALB
    ALB --> EC2_1
    ALB --> EC2_2
    NAT --> Internet
    EC2_1 --> RDS
    EC2_2 --> RDS
```

---

## Tech Stack

| Category | Technology | Purpose |
|----------|-----------|---------|
| **Provisioning** | Terraform 1.7+ | Infrastructure provisioning and state management |
| **Configuration** | Ansible 9.0+ | Server configuration and application deployment |
| **CI/CD** | GitHub Actions | Pipeline automation and orchestration |
| **Policy** | OPA / Conftest | Policy-as-code enforcement |
| **Testing** | Terratest + pytest | Infrastructure and integration testing |
| **Cost** | Infracost | Cloud cost estimation and PR comments |
| **Images** | Packer | Pre-baked AMI creation |
| **Security** | tfsec, checkov, trivy | Static analysis and vulnerability scanning |
| **Cloud** | AWS | Target cloud provider |
| **Linting** | tflint, ansible-lint | Code quality enforcement |

---

## Features

- **Multi-Environment Workflow**: Isolated dev, staging, and production environments with promotion gates
- **Policy-as-Code**: OPA/Conftest policies enforce VPC, compute, storage, security, and tagging standards
- **Automated CI/CD**: PR-driven workflow with plan previews, cost estimates, and security scans as comments
- **Drift Detection**: Nightly scheduled jobs detect and alert on infrastructure drift
- **Cost Management**: Infracost integration provides cost impact on every PR
- **Immutable AMIs**: Packer builds pre-hardened machine images for consistent deployments
- **Remote State**: S3 backend with DynamoDB locking prevents state conflicts
- **Security Scanning**: Multi-tool security pipeline (tfsec, checkov, trivy)
- **Infrastructure Testing**: Terratest for Go-based infra tests, pytest for integration validation
- **Runbooks**: Documented procedures for state locks, rollbacks, and disaster recovery

---

## Prerequisites

| Tool | Minimum Version | Installation |
|------|----------------|--------------|
| Terraform | 1.7.0 | [Install Guide](https://developer.hashicorp.com/terraform/downloads) |
| Ansible | 9.0 | `pip install ansible` |
| AWS CLI | 2.15+ | [Install Guide](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) |
| Packer | 1.10+ | [Install Guide](https://developer.hashicorp.com/packer/downloads) |
| tflint | 0.50+ | [Install Guide](https://github.com/terraform-linters/tflint) |
| tfsec | 1.28+ | [Install Guide](https://github.com/aquasecurity/tfsec) |
| checkov | 3.0+ | `pip install checkov` |
| conftest | 0.46+ | [Install Guide](https://www.conftest.dev/install/) |
| infracost | 0.10+ | [Install Guide](https://www.infracost.io/docs/) |
| Go | 1.21+ | For Terratest (optional) |

### AWS Credentials

```bash
export AWS_ACCESS_KEY_ID="your-access-key"
export AWS_SECRET_ACCESS_KEY="your-secret-key"
export AWS_DEFAULT_REGION="us-east-1"
```

Or configure via `aws configure` / SSO.

---

## Quick Start

```bash
# 1. Clone the repository
git clone https://github.com/themilton/iac-pipeline.git
cd iac-pipeline

# 2. Run the bootstrap script (installs tools, configures backends)
chmod +x scripts/bootstrap.sh
./scripts/bootstrap.sh

# 3. Copy and customize environment variables
cp terraform/environments/dev/terraform.tfvars.example terraform/environments/dev/terraform.tfvars

# 4. Initialize and plan for dev
cd terraform/environments/dev
terraform init
terraform plan -out=tfplan

# 5. Review the plan and apply
terraform apply tfplan

# 6. Configure servers with Ansible
cd ../../../ansible
ansible-playbook -i inventory/dev.yml playbooks/site.yml

# 7. Run smoke tests
cd ../tests/smoke
./post-deploy-check.sh dev
```

---

## Pipeline Workflow

### On Pull Request

1. **Format Check** — `terraform fmt -check` and `ansible-lint` enforce code style
2. **Lint** — `tflint` catches Terraform errors and deprecated syntax
3. **Security Scan** — `tfsec`, `checkov`, and `trivy` scan for misconfigurations
4. **Policy Check** — `conftest` evaluates OPA policies against the Terraform plan
5. **Plan** — `terraform plan` generates execution plan
6. **Cost Estimate** — `infracost` calculates cost impact
7. **PR Comment** — Plan output, cost diff, and policy results posted as PR comment

### On Merge to Main

1. **Dev Deploy** — Auto-applies to dev environment, runs smoke tests
2. **Staging Deploy** — Auto-applies to staging if dev passes, runs integration tests
3. **Prod Deploy** — Requires manual approval, then applies to production

### Nightly (Scheduled)

1. **Drift Detection** — Compares actual infrastructure against declared state
2. **Alert** — Slack/GitHub notification if drift is detected

---

## Environment Promotion

```
┌─────────┐     ┌────────────┐     ┌──────────────┐
│   Dev    │────▶│  Staging   │────▶│  Production  │
│  (auto)  │     │   (auto)   │     │  (approval)  │
└─────────┘     └────────────┘     └──────────────┘
     │                │                    │
  Smoke          Integration          Post-deploy
  Tests            Tests             Verification
```

See [docs/environment-promotion.md](docs/environment-promotion.md) for the complete promotion guide.

---

## Directory Structure

```
iac-pipeline/
├── terraform/
│   ├── modules/              # Reusable Terraform modules
│   │   ├── vpc/              # VPC, subnets, gateways, flow logs
│   │   ├── compute/          # EC2, ASG, EBS, IAM profiles
│   │   ├── security-group/   # Dynamic security group rules
│   │   ├── s3/               # S3 with encryption, versioning, lifecycle
│   │   └── dns/              # Route53 zones and records
│   ├── environments/         # Per-environment root modules
│   │   ├── dev/              # Dev: small instances, single AZ
│   │   ├── staging/          # Staging: medium instances, multi-AZ
│   │   └── prod/             # Prod: large instances, multi-AZ, HA
│   └── shared/               # Shared infra (state bucket, DNS zone)
├── ansible/
│   ├── inventory/            # Environment-specific inventories
│   ├── group_vars/           # Group-scoped variables
│   ├── playbooks/            # site, provision, webserver, security
│   └── roles/                # common, webserver, docker roles
├── policies/
│   └── terraform/            # OPA Rego policies + tests
├── packer/                   # Packer AMI templates + scripts
├── tests/
│   ├── smoke/                # Post-deploy smoke tests
│   └── integration/          # Python integration tests
├── scripts/                  # Utility scripts
├── .github/
│   └── workflows/            # GitHub Actions CI/CD pipelines
├── docs/                     # Guides and runbooks
├── Makefile                  # Common task runner
└── README.md
```

---

## Policy as Code

OPA/Conftest policies are enforced on every PR:

| Policy | File | Rules |
|--------|------|-------|
| **VPC** | `vpc.rego` | Flow logs required, /16 or smaller CIDR, min 2 AZs |
| **Compute** | `compute.rego` | No public IPs, approved instance types, monitoring enabled |
| **Storage** | `storage.rego` | Encryption required, versioning on, public access blocked |
| **Security** | `security.rego` | No 0.0.0.0/0 on SSH/RDP/DB ports, descriptions required |
| **Tagging** | `tagging.rego` | Environment, Project, Owner, ManagedBy tags required |

Run policies locally:

```bash
conftest test terraform/environments/dev/ --policy policies/terraform/
```

---

## Cost Management

Infracost runs on every PR and posts a cost breakdown comment:

```bash
# Estimate cost for an environment
make cost-estimate ENV=dev

# Output JSON report
./scripts/cost-estimate.sh dev --format json
```

---

## Drift Detection

Nightly drift detection runs via GitHub Actions:

```bash
# Manual drift check
./scripts/drift-detect.sh dev
```

If drift is found, the pipeline creates a GitHub Issue and sends a Slack notification with the diff.

---

## Troubleshooting

### State Lock Conflict

```bash
# Find the lock ID from the error message
terraform force-unlock <LOCK_ID>
```

See [docs/runbooks/state-lock-conflict.md](docs/runbooks/state-lock-conflict.md).

### Deployment Rollback

```bash
# Revert to previous state
terraform state pull > current.tfstate
terraform apply -target=module.compute -var="ami_id=previous_ami"
```

See [docs/runbooks/rollback-deployment.md](docs/runbooks/rollback-deployment.md).

### Common Issues

| Issue | Solution |
|-------|----------|
| `Error acquiring state lock` | Run `terraform force-unlock <LOCK_ID>` |
| `Provider version mismatch` | Run `terraform init -upgrade` |
| `Ansible SSH timeout` | Increase `timeout=60` in `ansible.cfg` |
| `Policy check failed` | Run `conftest test` locally to debug |
| `Infracost API error` | Verify `INFRACOST_API_KEY` is set |

---

## Security

- All secrets managed via GitHub Actions secrets (never in code)
- SSH key-only authentication (password auth disabled)
- CIS hardening applied via Ansible security playbook
- All S3 buckets encrypted with SSE-S3, public access blocked
- Security groups follow least-privilege (no 0.0.0.0/0 on sensitive ports)
- VPC flow logs enabled for network monitoring
- OPA policies prevent insecure configurations from reaching production
- Ansible Vault for sensitive configuration values
- Regular security scanning via tfsec, checkov, and trivy

---

## Future Improvements

- [ ] Migrate to Terraform workspaces for cleaner environment management
- [ ] Add Terratest Go tests for module validation
- [ ] Implement blue/green deployment strategy for production
- [ ] Add Kubernetes (EKS) module for container orchestration
- [ ] Integrate HashiCorp Vault for secrets management
- [ ] Add CloudFormation StackSet integration for AWS Organizations
- [ ] Implement gitops-style promotion with ArgoCD
- [ ] Add performance testing with k6 or Locust
- [ ] Multi-region disaster recovery with Route53 failover
- [ ] Service mesh with Istio or AWS App Mesh

---

## Resume Bullet Points

- Designed and implemented a multi-environment IaC pipeline using Terraform and Ansible on AWS, automating provisioning and configuration across dev, staging, and production with GitHub Actions CI/CD
- Enforced policy-as-code with OPA/Conftest across 5 policy domains (VPC, compute, storage, security, tagging), preventing insecure configurations from reaching production
- Integrated cost management via Infracost PR comments, enabling engineering teams to review infrastructure cost impact before merging changes
- Built automated drift detection with nightly scheduled scans, reducing undetected infrastructure divergence from days to under 24 hours

---

## License

This project is licensed under the MIT License — see the [LICENSE](LICENSE) file for details.
