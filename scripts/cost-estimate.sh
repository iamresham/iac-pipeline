#!/bin/bash
# =============================================================================
# Cost Estimate - Run infracost breakdown and output JSON
# Usage: ./scripts/cost-estimate.sh <environment> [--format json|table|html]
# =============================================================================
set -euo pipefail

ENV="${1:?Usage: $0 <environment> [--format json|table|html]}"
FORMAT="table"
OUTPUT_FILE="infracost-breakdown-${ENV}.json"

# Parse optional flags
shift
while [[ $# -gt 0 ]]; do
    case "$1" in
        --format)
            FORMAT="$2"
            shift 2
            ;;
        --output)
            OUTPUT_FILE="$2"
            shift 2
            ;;
        *)
            shift
            ;;
    esac
done

TF_DIR="terraform/environments/${ENV}"

if [ ! -d "$TF_DIR" ]; then
    echo "ERROR: Environment directory not found: $TF_DIR"
    echo "Available environments:"
    ls terraform/environments/ 2>/dev/null || echo "  (none)"
    exit 1
fi

# Check prerequisites
command -v infracost >/dev/null 2>&1 || { echo "ERROR: infracost not installed"; exit 1; }
[ -n "${INFRACOST_API_KEY:-}" ] || { echo "ERROR: INFRACOST_API_KEY not set"; exit 1; }

echo "================================================"
echo " Infracost Breakdown: ${ENV}"
echo " $(date)"
echo "================================================"
echo ""

cd "${TF_DIR}"

# Initialize terraform if needed
if [ ! -d ".terraform" ]; then
    echo "Initializing Terraform..."
    terraform init -input=false -backend=false
fi

# Run infracost breakdown
echo "Running infracost breakdown..."
echo ""

case "$FORMAT" in
    json)
        infracost breakdown \
            --path . \
            --format json \
            --out-file "../../${OUTPUT_FILE}" \
            2>&1

        echo ""
        echo "JSON output saved to: ${OUTPUT_FILE}"
        ;;
    table)
        infracost breakdown \
            --path . \
            --format table \
            2>&1

        # Also save JSON for CI consumption
        infracost breakdown \
            --path . \
            --format json \
            --out-file "../../${OUTPUT_FILE}" \
            2>/dev/null
        ;;
    html)
        infracost breakdown \
            --path . \
            --format html \
            --out-file "../../infracost-breakdown-${ENV}.html" \
            2>&1

        echo ""
        echo "HTML output saved to: infracost-breakdown-${ENV}.html"
        ;;
    *)
        echo "ERROR: Unknown format '${FORMAT}'. Use json, table, or html."
        exit 1
        ;;
esac

echo ""
echo "================================================"
echo " Cost estimate complete for ${ENV}"
echo "================================================"
