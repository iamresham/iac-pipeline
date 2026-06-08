#!/bin/bash
# =============================================================================
# Bootstrap - Full first-time setup
# Installs tools, configures backends, runs initial apply
# Usage: ./scripts/bootstrap.sh
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
REGION="${AWS_DEFAULT_REGION:-us-east-1}"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
CYAN='\033[0;36m'
NC='\033[0m'

info() { echo -e "${CYAN}[INFO]${NC} $1"; }
ok() { echo -e "${GREEN}[OK]${NC} $1"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
err() { echo -e "${RED}[ERROR]${NC} $1"; }

echo ""
echo "================================================"
echo "  IaC Pipeline - Bootstrap Script"
echo "  $(date)"
echo "================================================"
echo ""

# -----------------------------------------------------------------------------
# Check prerequisites
# -----------------------------------------------------------------------------
info "Checking prerequisites..."

check_command() {
    if command -v "$1" >/dev/null 2>&1; then
        local version
        version=$("$1" --version 2>/dev/null | head -1 || echo "unknown")
        ok "$1: $version"
        return 0
    else
        err "$1: not found"
        return 1
    fi
}

MISSING=0
check_command terraform || MISSING=$((MISSING + 1))
check_command ansible || MISSING=$((MISSING + 1))
check_command aws || MISSING=$((MISSING + 1))
check_command packer || MISSING=$((MISSING + 1))
check_command tflint || MISSING=$((MISSING + 1))
check_command tfsec || MISSING=$((MISSING + 1))
check_command conftest || MISSING=$((MISSING + 1))
check_command infracost || MISSING=$((MISSING + 1))

if [ "$MISSING" -gt 0 ]; then
    echo ""
    err "$MISSING required tools are missing. Install them and re-run."
    echo "  See README.md#prerequisites for installation links."
    exit 1
fi

# Check AWS credentials
info "Verifying AWS credentials..."
if aws sts get-caller-identity >/dev/null 2>&1; then
    AWS_ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
    ok "AWS credentials valid (Account: ${AWS_ACCOUNT})"
else
    err "AWS credentials not configured. Run 'aws configure' or set environment variables."
    exit 1
fi

# -----------------------------------------------------------------------------
# Set up remote state backends
# -----------------------------------------------------------------------------
echo ""
info "Setting up remote state backends..."

for env in dev staging prod shared; do
    echo ""
    echo "--- Setting up backend for: ${env} ---"
    bash "${SCRIPT_DIR}/setup-backend.sh" "${env}" "${REGION}"
done

# -----------------------------------------------------------------------------
# Initialize Terraform for each environment
# -----------------------------------------------------------------------------
echo ""
info "Initializing Terraform for each environment..."

for env in shared dev staging prod; do
    echo ""
    echo "--- Initializing: ${env} ---"

    if [ "$env" = "shared" ]; then
        TF_DIR="${PROJECT_DIR}/terraform/shared"
    else
        TF_DIR="${PROJECT_DIR}/terraform/environments/${env}"
    fi

    cd "${TF_DIR}"
    terraform init -input=false
    ok "${env} initialized"
done

# -----------------------------------------------------------------------------
# Apply shared infrastructure first
# -----------------------------------------------------------------------------
echo ""
info "Applying shared infrastructure..."
cd "${PROJECT_DIR}/terraform/shared"
terraform plan -out=tfplan -input=false
echo ""
echo -e "${YELLOW}Review the plan above. Apply shared infrastructure? [y/N]${NC}"
read -r confirm
if [ "$confirm" = "y" ]; then
    terraform apply -input=false tfplan
    ok "Shared infrastructure applied"
else
    warn "Skipped shared infrastructure apply"
fi
rm -f tfplan

# -----------------------------------------------------------------------------
# Validate Packer templates
# -----------------------------------------------------------------------------
echo ""
info "Validating Packer templates..."
cd "${PROJECT_DIR}/packer"
packer validate webserver.pkr.hcl
ok "Packer templates valid"

# -----------------------------------------------------------------------------
# Run linting
# -----------------------------------------------------------------------------
echo ""
info "Running code quality checks..."

cd "${PROJECT_DIR}"
terraform fmt -recursive terraform/
ok "Terraform formatted"

cd "${PROJECT_DIR}/ansible"
if command -v ansible-lint >/dev/null 2>&1; then
    ansible-lint playbooks/ roles/ || warn "Ansible lint found issues (non-blocking)"
fi

# -----------------------------------------------------------------------------
# Run policy tests
# -----------------------------------------------------------------------------
echo ""
info "Running OPA policy tests..."
cd "${PROJECT_DIR}"
conftest test policies/terraform/ --policy policies/terraform/ || warn "Some policy tests may need updating"
ok "Policy tests complete"

# -----------------------------------------------------------------------------
# Summary
# -----------------------------------------------------------------------------
echo ""
echo "================================================"
echo -e " ${GREEN}Bootstrap Complete!${NC}"
echo ""
echo " Next steps:"
echo "   1. Copy terraform.tfvars.example to terraform.tfvars in each environment"
echo "   2. Review and customize variable values"
echo "   3. Build Packer AMI: make packer-build"
echo "   4. Apply dev: make plan ENV=dev && make apply-plan ENV=dev"
echo "   5. Configure servers: make ansible-site ENV=dev"
echo "   6. Run smoke tests: ./tests/smoke/post-deploy-check.sh dev"
echo ""
echo " See README.md for full documentation."
echo "================================================"
