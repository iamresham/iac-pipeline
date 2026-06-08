#!/bin/bash
# =============================================================================
# Setup Backend - Create S3 Bucket + DynamoDB Table for Terraform Remote State
# Usage: ./scripts/setup-backend.sh <environment> <region>
# =============================================================================
set -euo pipefail

ENV="${1:?Usage: $0 <environment> [region]}"
REGION="${2:-us-east-1}"

BUCKET_NAME="iac-pipeline-state-${ENV}"
TABLE_NAME="iac-pipeline-lock-${ENV}"

echo "================================================"
echo " Setting up Terraform backend for: ${ENV}"
echo " Region: ${REGION}"
echo " Bucket: ${BUCKET_NAME}"
echo " Table:  ${TABLE_NAME}"
echo "================================================"

# -----------------------------------------------------------------------------
# Check prerequisites
# -----------------------------------------------------------------------------
command -v aws >/dev/null 2>&1 || { echo "ERROR: AWS CLI not installed"; exit 1; }
aws sts get-caller-identity >/dev/null 2>&1 || { echo "ERROR: AWS credentials not configured"; exit 1; }

# -----------------------------------------------------------------------------
# Create S3 Bucket
# -----------------------------------------------------------------------------
echo ""
echo "--- Creating S3 bucket: ${BUCKET_NAME} ---"

if aws s3api head-bucket --bucket "${BUCKET_NAME}" 2>/dev/null; then
    echo "  Bucket already exists, skipping creation."
else
    aws s3api create-bucket \
        --bucket "${BUCKET_NAME}" \
        --region "${REGION}" \
        $([ "${REGION}" != "us-east-1" ] && echo "--create-bucket-configuration LocationConstraint=${REGION}" || echo "")

    echo "  Bucket created."
fi

# Enable versioning
echo "  Enabling versioning..."
aws s3api put-bucket-versioning \
    --bucket "${BUCKET_NAME}" \
    --versioning-configuration Status=Enabled

# Enable encryption
echo "  Enabling encryption..."
aws s3api put-bucket-encryption \
    --bucket "${BUCKET_NAME}" \
    --server-side-encryption-configuration '{
        "Rules": [{
            "ApplyServerSideEncryptionByDefault": {
                "SSEAlgorithm": "AES256"
            }
        }]
    }'

# Block public access
echo "  Blocking public access..."
aws s3api put-public-access-block \
    --bucket "${BUCKET_NAME}" \
    --public-access-block-configuration \
        BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true

# Enable lifecycle rule for old versions
echo "  Configuring lifecycle rules..."
aws s3api put-bucket-lifecycle-configuration \
    --bucket "${BUCKET_NAME}" \
    --lifecycle-configuration '{
        "Rules": [{
            "ID": "expire-old-state-versions",
            "Status": "Enabled",
            "NoncurrentVersionExpiration": {
                "NoncurrentDays": 90
            }
        }]
    }'

echo "  S3 bucket configured."

# -----------------------------------------------------------------------------
# Create DynamoDB Table
# -----------------------------------------------------------------------------
echo ""
echo "--- Creating DynamoDB table: ${TABLE_NAME} ---"

if aws dynamodb describe-table --table-name "${TABLE_NAME}" --region "${REGION}" >/dev/null 2>&1; then
    echo "  Table already exists, skipping creation."
else
    aws dynamodb create-table \
        --table-name "${TABLE_NAME}" \
        --attribute-definitions AttributeName=LockID,AttributeType=S \
        --key-schema AttributeName=LockID,KeyType=HASH \
        --billing-mode PAY_PER_REQUEST \
        --region "${REGION}" \
        --tags Key=Project,Value=iac-pipeline Key=Environment,Value="${ENV}" Key=ManagedBy,Value=script

    echo "  Waiting for table to become active..."
    aws dynamodb wait table-exists \
        --table-name "${TABLE_NAME}" \
        --region "${REGION}"

    echo "  Table created and active."
fi

# Enable point-in-time recovery
echo "  Enabling point-in-time recovery..."
aws dynamodb update-continuous-backups \
    --table-name "${TABLE_NAME}" \
    --point-in-time-recovery-specification PointInTimeRecoveryEnabled=true \
    --region "${REGION}" \
    2>/dev/null || echo "  (PITR may already be enabled)"

echo ""
echo "================================================"
echo " Backend setup complete for ${ENV}!"
echo ""
echo " S3 Bucket:  ${BUCKET_NAME}"
echo " DynamoDB:   ${TABLE_NAME}"
echo " Region:     ${REGION}"
echo ""
echo " Add this to your backend.tf:"
echo ""
echo " terraform {"
echo "   backend \"s3\" {"
echo "     bucket         = \"${BUCKET_NAME}\""
echo "     key            = \"${ENV}/terraform.tfstate\""
echo "     region         = \"${REGION}\""
echo "     encrypt        = true"
echo "     dynamodb_table = \"${TABLE_NAME}\""
echo "   }"
echo " }"
echo "================================================"
