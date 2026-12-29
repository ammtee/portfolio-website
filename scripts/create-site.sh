#!/usr/bin/env bash
# Build the hosting once: private S3 bucket, Origin Access Control and a
# CloudFront distribution with HTTPS on the free *.cloudfront.net address.
# Then lock the bucket to that distribution and upload the site.
# Usage: BUCKET=portfolio-yourname-123 ./scripts/create-site.sh
set -euo pipefail
: "${BUCKET:?set BUCKET}"
REGION="${AWS_REGION:-us-east-1}"
export AWS_DEFAULT_REGION="$REGION"
DIR="$(cd "$(dirname "$0")/.." && pwd)"
ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
ORIGIN_DOMAIN="${BUCKET}.s3.${REGION}.amazonaws.com"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
log() { echo "==> $*"; }

log "Bucket $BUCKET (private)"
if ! aws s3api head-bucket --bucket "$BUCKET" 2>/dev/null; then
  if [[ "$REGION" == "us-east-1" ]]; then
    aws s3api create-bucket --bucket "$BUCKET" >/dev/null
  else
    aws s3api create-bucket --bucket "$BUCKET" --create-bucket-configuration "LocationConstraint=$REGION" >/dev/null
  fi
fi
aws s3api put-public-access-block --bucket "$BUCKET" --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true

log "Origin Access Control"
OAC_NAME="${BUCKET}-oac"
OAC_ID="$(aws cloudfront list-origin-access-controls \
  --query "OriginAccessControlList.Items[?Name=='$OAC_NAME'].Id | [0]" --output text)"
if [[ -z "$OAC_ID" || "$OAC_ID" == "None" ]]; then
  OAC_ID="$(aws cloudfront create-origin-access-control --origin-access-control-config \
    "Name=$OAC_NAME,SigningProtocol=sigv4,SigningBehavior=always,OriginAccessControlOriginType=s3" \
    --query OriginAccessControl.Id --output text)"
fi

DISTRIBUTION_ID="$(aws cloudfront list-distributions \
  --query "DistributionList.Items[?Origins.Items[0].DomainName=='$ORIGIN_DOMAIN'].Id | [0]" --output text 2>/dev/null || true)"
if [[ -z "$DISTRIBUTION_ID" || "$DISTRIBUTION_ID" == "None" ]]; then
  log "CloudFront distribution"
  cat > "$TMP/dist.json" <<JSON
{
  "CallerReference": "$(date +%s)",
  "Comment": "Portfolio site",
  "Enabled": true,
  "DefaultRootObject": "index.html",
  "PriceClass": "PriceClass_100",
  "HttpVersion": "http2and3",
  "Origins": { "Quantity": 1, "Items": [{
    "Id": "s3-$BUCKET", "DomainName": "$ORIGIN_DOMAIN", "OriginAccessControlId": "$OAC_ID",
    "S3OriginConfig": { "OriginAccessIdentity": "" } }] },
  "DefaultCacheBehavior": {
    "TargetOriginId": "s3-$BUCKET", "ViewerProtocolPolicy": "redirect-to-https",
    "CachePolicyId": "658327ea-f89d-4fab-a63d-7e88639e58f6", "Compress": true,
    "AllowedMethods": { "Quantity": 2, "Items": ["GET", "HEAD"] } },
  "CustomErrorResponses": { "Quantity": 1, "Items": [
    { "ErrorCode": 403, "ResponsePagePath": "/404.html", "ResponseCode": "404", "ErrorCachingMinTTL": 60 } ] }
}
JSON
  DISTRIBUTION_ID="$(aws cloudfront create-distribution --distribution-config "file://$TMP/dist.json" \
    --query Distribution.Id --output text)"
fi
DOMAIN="$(aws cloudfront get-distribution --id "$DISTRIBUTION_ID" --query Distribution.DomainName --output text)"

log "Bucket policy: only distribution $DISTRIBUTION_ID can read"
sed -e "s/__ACCOUNT_ID__/$ACCOUNT_ID/g" -e "s/__BUCKET__/$BUCKET/g" \
    -e "s/__DISTRIBUTION_ID__/$DISTRIBUTION_ID/g" "$DIR/iam/bucket-policy.json" > "$TMP/policy.json"
aws s3api put-bucket-policy --bucket "$BUCKET" --policy "file://$TMP/policy.json"

BUCKET="$BUCKET" DISTRIBUTION_ID="$DISTRIBUTION_ID" bash "$DIR/scripts/deploy.sh"
log "Site: https://$DOMAIN (first deploy can take a few minutes to reach every edge location)"
