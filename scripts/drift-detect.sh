#!/bin/bash
# =============================================================================
# Drift Detection - Detect and report infrastructure drift
# Usage: ./scripts/drift-detect.sh <environment>
# =============================================================================
set -euo pipefail

ENV="${1:?Usage: $0 <environment>}"
TF_DIR="terraform/environments/${ENV}"
DRIFT_REPORT="drift-report-${ENV}-$(date +%Y%m%d-%H%M%S).txt"
EXIT_CODE=0

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
CYAN='\033[0;36m'
NC='\033[0m'

if [ ! -d "$TF_DIR" ]; then
    echo "ERROR: Environment directory not found: $TF_DIR"
    exit 1
fi

echo "================================================"
echo " Drift Detection: ${ENV}"
echo " $(date)"
echo "================================================"
echo ""

cd "${TF_DIR}"

# Initialize terraform
echo "--- Initializing Terraform ---"
terraform init -input=false 2>&1 | tail -3
echo ""

# Run terraform plan and capture output
echo "--- Running terraform plan ---"
PLAN_OUTPUT=$(terraform plan -detailed-exitcode -no-color -input=false 2>&1) || EXIT_CODE=$?

# Exit codes:
# 0 = no changes (no drift)
# 1 = error
# 2 = changes detected (drift found)

{
    echo "Drift Detection Report"
    echo "====================="
    echo "Environment: ${ENV}"
    echo "Timestamp: $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
    echo "Directory: $(pwd)"
    echo ""
    echo "Plan Output:"
    echo "------------"
    echo "$PLAN_OUTPUT"
} > "$DRIFT_REPORT"

case $EXIT_CODE in
    0)
        echo -e "${GREEN}[OK]${NC} No drift detected. Infrastructure matches declared state."
        rm -f "$DRIFT_REPORT"
        ;;
    1)
        echo -e "${RED}[ERROR]${NC} Terraform plan failed."
        echo ""
        echo "$PLAN_OUTPUT"
        echo ""
        echo "Full report: $DRIFT_REPORT"
        EXIT_CODE=1
        ;;
    2)
        echo -e "${YELLOW}[DRIFT DETECTED]${NC} Infrastructure has changed outside of Terraform."
        echo ""

        # Parse and summarize drift
        ADDED=$(echo "$PLAN_OUTPUT" | grep -c "will be created" || true)
        CHANGED=$(echo "$PLAN_OUTPUT" | grep -c "will be updated" || true)
        DESTROYED=$(echo "$PLAN_OUTPUT" | grep -c "will be destroyed" || true)

        echo "  Summary:"
        [ "$ADDED" -gt 0 ] && echo -e "    ${CYAN}+${NC} Resources to create:  ${ADDED}"
        [ "$CHANGED" -gt 0 ] && echo -e "    ${YELLOW}~${NC} Resources to update:  ${CHANGED}"
        [ "$DESTROYED" -gt 0 ] && echo -e "    ${RED}-${NC} Resources to destroy: ${DESTROYED}"

        echo ""
        echo "  Changed resources:"
        echo "$PLAN_OUTPUT" | grep -E "^  # .* (will be|must be)" | head -20 | while read -r line; do
            echo "    $line"
        done

        echo ""
        echo "  Full report: $DRIFT_REPORT"
        echo ""
        echo "  Recommended actions:"
        echo "    1. Review the drift report"
        echo "    2. If changes were intentional: terraform import or update .tf files"
        echo "    3. If changes were accidental: terraform apply to restore state"
        echo "    4. Create a GitHub Issue to track the drift resolution"

        EXIT_CODE=2
        ;;
esac

echo ""
echo "================================================"

exit $EXIT_CODE
