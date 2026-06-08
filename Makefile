# Infrastructure as Code Pipeline - Makefile
# Usage: make <target> [ENV=dev|staging|prod]

SHELL := /bin/bash
.DEFAULT_GOAL := help

ENV ?= dev
TF_DIR := terraform/environments/$(ENV)
TF_VARS := -var-file=terraform.tfvars
POLICY_DIR := policies/terraform
ANSIBLE_DIR := ansible

# Colors for terminal output
GREEN  := \033[0;32m
YELLOW := \033[0;33m
RED    := \033[0;31m
CYAN   := \033[0;36m
NC     := \033[0m

.PHONY: help
help: ## Show this help message
	@echo "Infrastructure as Code Pipeline"
	@echo ""
	@echo "Usage: make <target> [ENV=dev|staging|prod]"
	@echo ""
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  $(CYAN)%-20s$(NC) %s\n", $$1, $$2}'

# ==========================
# Terraform Commands
# ==========================

.PHONY: init
init: ## Initialize Terraform for the specified environment
	@echo -e "$(CYAN)Initializing Terraform for $(ENV)...$(NC)"
	cd $(TF_DIR) && terraform init -input=false

.PHONY: plan
plan: init ## Generate Terraform execution plan
	@echo -e "$(CYAN)Planning Terraform changes for $(ENV)...$(NC)"
	cd $(TF_DIR) && terraform plan $(TF_VARS) -out=tfplan -input=false

.PHONY: apply
apply: ## Apply Terraform changes to the specified environment
	@echo -e "$(YELLOW)Applying Terraform changes to $(ENV)...$(NC)"
	cd $(TF_DIR) && terraform apply $(TF_VARS) -input=false

.PHONY: apply-plan
apply-plan: ## Apply a previously generated plan
	@echo -e "$(YELLOW)Applying saved plan to $(ENV)...$(NC)"
	cd $(TF_DIR) && terraform apply -input=false tfplan

.PHONY: destroy
destroy: ## Destroy infrastructure in the specified environment (USE WITH CAUTION)
	@echo -e "$(RED)WARNING: Destroying infrastructure in $(ENV)!$(NC)"
	@read -p "Are you sure? [y/N] " confirm && [ "$$confirm" = "y" ] || exit 1
	cd $(TF_DIR) && terraform destroy $(TF_VARS) -input=false

.PHONY: output
output: ## Show Terraform outputs for the specified environment
	cd $(TF_DIR) && terraform output

.PHONY: state-list
state-list: ## List resources in Terraform state
	cd $(TF_DIR) && terraform state list

.PHONY: import
import: ## Import existing resource (usage: make import ADDR=module.x.aws_instance.y ID=i-xxx)
	cd $(TF_DIR) && terraform import $(TF_VARS) $(ADDR) $(ID)

# ==========================
# Code Quality
# ==========================

.PHONY: fmt
fmt: ## Format Terraform and Ansible files
	@echo -e "$(CYAN)Formatting Terraform files...$(NC)"
	terraform fmt -recursive terraform/
	@echo -e "$(GREEN)Done.$(NC)"

.PHONY: fmt-check
fmt-check: ## Check Terraform formatting without changing files
	@echo -e "$(CYAN)Checking Terraform formatting...$(NC)"
	terraform fmt -check -recursive terraform/
	@echo -e "$(GREEN)Formatting OK.$(NC)"

.PHONY: lint
lint: ## Run all linters (tflint, ansible-lint)
	@echo -e "$(CYAN)Running tflint...$(NC)"
	tflint --recursive terraform/
	@echo -e "$(CYAN)Running ansible-lint...$(NC)"
	cd $(ANSIBLE_DIR) && ansible-lint playbooks/ roles/
	@echo -e "$(GREEN)All lint checks passed.$(NC)"

.PHONY: validate
validate: ## Validate Terraform configuration
	@echo -e "$(CYAN)Validating Terraform for $(ENV)...$(NC)"
	cd $(TF_DIR) && terraform validate
	@echo -e "$(GREEN)Validation passed.$(NC)"

.PHONY: test
test: ## Run policy tests and integration tests
	@echo -e "$(CYAN)Running OPA policy tests...$(NC)"
	conftest test $(POLICY_DIR)/ --policy $(POLICY_DIR)/
	@echo -e "$(CYAN)Running integration tests...$(NC)"
	cd tests/integration && python -m pytest -v
	@echo -e "$(GREEN)All tests passed.$(NC)"

# ==========================
# Security
# ==========================

.PHONY: security-scan
security-scan: ## Run security scanners (tfsec, checkov, trivy)
	@echo -e "$(CYAN)Running tfsec...$(NC)"
	tfsec terraform/ --soft-fail
	@echo -e "$(CYAN)Running checkov...$(NC)"
	checkov -d terraform/ --quiet
	@echo -e "$(CYAN)Running trivy...$(NC)"
	trivy config terraform/ --severity HIGH,CRITICAL
	@echo -e "$(GREEN)Security scan complete.$(NC)"

.PHONY: policy-check
policy-check: ## Run OPA/Conftest policy checks
	@echo -e "$(CYAN)Running conftest against Terraform plan...$(NC)"
	cd $(TF_DIR) && terraform plan $(TF_VARS) -out=tfplan -input=false
	cd $(TF_DIR) && terraform show -json tfplan > plan.json
	conftest test $(TF_DIR)/plan.json --policy $(POLICY_DIR)/
	@rm -f $(TF_DIR)/plan.json
	@echo -e "$(GREEN)Policy checks passed.$(NC)"

# ==========================
# Cost Management
# ==========================

.PHONY: cost-estimate
cost-estimate: ## Run infracost cost estimation
	@echo -e "$(CYAN)Running infracost breakdown for $(ENV)...$(NC)"
	./scripts/cost-estimate.sh $(ENV)

# ==========================
# Ansible
# ==========================

.PHONY: ansible-provision
ansible-provision: ## Run Ansible provisioning playbook
	@echo -e "$(CYAN)Running Ansible provisioning for $(ENV)...$(NC)"
	cd $(ANSIBLE_DIR) && ansible-playbook -i inventory/$(ENV).yml playbooks/provision.yml

.PHONY: ansible-site
ansible-site: ## Run Ansible site playbook (full configuration)
	@echo -e "$(CYAN)Running Ansible site playbook for $(ENV)...$(NC)"
	cd $(ANSIBLE_DIR) && ansible-playbook -i inventory/$(ENV).yml playbooks/site.yml

.PHONY: ansible-security
ansible-security: ## Run Ansible security hardening playbook
	@echo -e "$(CYAN)Running Ansible security hardening for $(ENV)...$(NC)"
	cd $(ANSIBLE_DIR) && ansible-playbook -i inventory/$(ENV).yml playbooks/security.yml

# ==========================
# Packer
# ==========================

.PHONY: packer-validate
packer-validate: ## Validate Packer templates
	packer validate packer/webserver.pkr.hcl

.PHONY: packer-build
packer-build: ## Build Packer AMI
	packer build packer/webserver.pkr.hcl

# ==========================
# Utility
# ==========================

.PHONY: drift-detect
drift-detect: ## Detect infrastructure drift
	@echo -e "$(CYAN)Detecting drift for $(ENV)...$(NC)"
	./scripts/drift-detect.sh $(ENV)

.PHONY: clean
clean: ## Remove generated files and caches
	@echo -e "$(CYAN)Cleaning generated files...$(NC)"
	find terraform/ -name ".terraform" -type d -exec rm -rf {} + 2>/dev/null || true
	find terraform/ -name "*.tfplan" -delete 2>/dev/null || true
	find terraform/ -name "tfplan" -delete 2>/dev/null || true
	find terraform/ -name "plan.json" -delete 2>/dev/null || true
	find terraform/ -name ".terraform.lock.hcl" -delete 2>/dev/null || true
	rm -f infracost-output.json infracost-breakdown.json
	@echo -e "$(GREEN)Clean complete.$(NC)"

.PHONY: all
all: fmt-check lint validate security-scan policy-check plan ## Run all checks and generate plan
