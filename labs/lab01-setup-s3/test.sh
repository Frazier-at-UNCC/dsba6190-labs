#!/usr/bin/env bash
# Lab 1 acceptance test — Environment setup + a production-grade S3 data lake.
#
# Run:  LAB_STUDENT_ID=<your-id> ./test.sh

# shellcheck disable=SC1091
source "$(dirname "$0")/../_harness/env.sh"

echo "== Lab 1 · Preflight (credentials & region) =="
assert_success "AWS credentials are valid (sts get-caller-identity)" aws sts get-caller-identity
assert_eq     "Working region is us-east-1" "us-east-1" "${AWS_DEFAULT_REGION}"
assert_eq "Caller resolves to a 12-digit account id" "12" \
  "$(aws sts get-caller-identity --query Account --output text 2>/dev/null | tr -d '\n' | wc -c | tr -d ' ')"

echo
echo "== Lab 1 · Capability probes =="
probe "S3: list buckets" aws s3 ls

echo
echo "== Lab 1 · Bucket exists & is hardened =="
assert_success "Data-lake bucket '$LAB_BUCKET' exists" aws s3api head-bucket --bucket "$LAB_BUCKET"
assert_eq "Versioning is Enabled" "Enabled" \
  "$(aws s3api get-bucket-versioning --bucket "$LAB_BUCKET" --query Status --output text 2>/dev/null)"
assert_eq "Default encryption is on (AES256)" "AES256" \
  "$(aws s3api get-bucket-encryption --bucket "$LAB_BUCKET" \
      --query 'ServerSideEncryptionConfiguration.Rules[0].ApplyServerSideEncryptionByDefault.SSEAlgorithm' --output text 2>/dev/null)"
assert_eq "Public access is blocked (BlockPublicAcls)" "True" \
  "$(aws s3api get-public-access-block --bucket "$LAB_BUCKET" \
      --query 'PublicAccessBlockConfiguration.BlockPublicAcls' --output text 2>/dev/null)"
assert_eq "Public access is blocked (RestrictPublicBuckets)" "True" \
  "$(aws s3api get-public-access-block --bucket "$LAB_BUCKET" \
      --query 'PublicAccessBlockConfiguration.RestrictPublicBuckets' --output text 2>/dev/null)"
assert_contains "Cost-allocation tag Project=DSBA6910" \
  "$(aws s3api get-bucket-tagging --bucket "$LAB_BUCKET" --query 'TagSet' --output text 2>/dev/null)" \
  "DSBA6910"

echo
echo "== Lab 1 · Zone structure (raw/curated/scripts/athena-results/logs) =="
assert_s3_object_exists "raw/ holds the source extract"  "$LAB_BUCKET" "$LAB_RAW_KEY"
assert_s3_object_exists "curated/ zone marker"          "$LAB_BUCKET" "curated/.keep"
assert_s3_object_exists "scripts/ zone marker"          "$LAB_BUCKET" "scripts/.keep"
assert_s3_object_exists "athena-results/ zone marker"   "$LAB_BUCKET" "athena-results/.keep"
assert_s3_object_exists "logs/ zone marker"             "$LAB_BUCKET" "logs/.keep"

echo
echo "== Lab 1 · The extract landed intact =="
assert_ge "extract is a real dataset (>= 10 MB)" \
  "$(aws s3api head-object --bucket "$LAB_BUCKET" --key "$LAB_RAW_KEY" \
      --query 'ContentLength' --output text 2>/dev/null)" 10000000
assert_ge "manifest recorded the row count" "${LAB_TOTAL_ROWS:-0}" 1000

echo
echo "== Lab 1 · Versioning demonstrated =="
assert_ge "raw extract has >= 2 object versions" \
  "$(aws s3api list-object-versions --bucket "$LAB_BUCKET" --prefix "$LAB_RAW_KEY" \
      --query 'length(Versions)' --output text 2>/dev/null)" 2

summary
