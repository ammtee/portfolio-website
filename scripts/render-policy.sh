#!/usr/bin/env bash
# Print an IAM template from iam/ with real values filled in.
# Usage: BUCKET=b DISTRIBUTION_ID=E123 ./scripts/render-policy.sh iam/bucket-policy.json
set -euo pipefail
: "${BUCKET:?set BUCKET}" "${DISTRIBUTION_ID:?set DISTRIBUTION_ID}"
ACCOUNT_ID="${ACCOUNT_ID:-$(aws sts get-caller-identity --query Account --output text)}"
sed -e "s/__ACCOUNT_ID__/$ACCOUNT_ID/g" -e "s/__BUCKET__/$BUCKET/g" \
    -e "s/__DISTRIBUTION_ID__/$DISTRIBUTION_ID/g" "$1"
