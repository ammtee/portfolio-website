#!/usr/bin/env bash
# Upload the site to S3 and clear the CloudFront cache.
# Usage: BUCKET=my-bucket DISTRIBUTION_ID=E123ABC ./scripts/deploy.sh
set -euo pipefail
: "${BUCKET:?set BUCKET}" "${DISTRIBUTION_ID:?set DISTRIBUTION_ID}"
SITE_DIR="$(cd "$(dirname "$0")/../site" && pwd)"

# HTML changes often, so short cache. CSS can stay cached longer.
aws s3 sync "$SITE_DIR" "s3://$BUCKET" --delete --exclude "*" --include "*.html" --cache-control "max-age=60"
aws s3 sync "$SITE_DIR" "s3://$BUCKET" --delete --exclude "*.html" --cache-control "max-age=86400"

aws cloudfront create-invalidation --distribution-id "$DISTRIBUTION_ID" --paths "/*" \
  --query Invalidation.Id --output text
echo "Deployed. CloudFront usually picks it up within a minute or two."
