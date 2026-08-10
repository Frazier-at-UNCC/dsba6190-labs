#!/usr/bin/env bash
# Lab 9 acceptance test — Cataloging (Glue crawler) & data lifecycle (S3).
#
# Run:  LAB_STUDENT_ID=<your-id> ./test.sh
#
# RED before the lab: no crawler, no crawler-created table, no lifecycle rule.
# GREEN: a crawler has populated a 'trips' table and an S3 Lifecycle policy is set.

# shellcheck disable=SC1091
source "$(dirname "$0")/../_harness/env.sh"

DB="dsba6910_${LAB_STUDENT_ID}"
CRAWLER="dsba6910_${LAB_STUDENT_ID}_raw_crawler"

echo "== Lab 9 · Preflight =="
assert_success "raw extract present (Lab 1)" \
  aws s3api head-object --bucket "$LAB_BUCKET" --key "$LAB_RAW_KEY"

echo
echo "== Lab 9 · Capability probes =="
probe "Glue: list crawlers" aws glue get-crawlers

echo
echo "== Lab 9 · Acceptance (crawler cataloged + lifecycle set) =="
assert_success "Crawler '$CRAWLER' exists"                aws glue get-crawler --name "$CRAWLER"
assert_eq "Crawler API reports a completed run" "SUCCEEDED" \
  "$(aws glue get-crawler --name "$CRAWLER" --query 'Crawler.LastCrawl.Status' --output text 2>/dev/null)"
assert_success "Crawler-created table 'trips' in catalog" aws glue get-table --database-name "$DB" --name trips
assert_ge "inferred schema has >= 9 columns" \
  "$(aws glue get-table --database-name "$DB" --name trips --query 'length(Table.StorageDescriptor.Columns)' --output text 2>/dev/null)" 9
assert_success "S3 Lifecycle configuration is set"        aws s3api get-bucket-lifecycle-configuration --bucket "$LAB_BUCKET"
assert_contains "lifecycle transitions to STANDARD_IA" \
  "$(aws s3api get-bucket-lifecycle-configuration --bucket "$LAB_BUCKET" --query 'Rules' --output text 2>/dev/null)" \
  "STANDARD_IA"

summary
