#!/usr/bin/env bash
# Lab 3 acceptance test — Batch ingestion with AWS Lambda (data + manifest + config).
#
# Run:  LAB_STUDENT_ID=<your-id> ./test.sh

# shellcheck disable=SC1091
source "$(dirname "$0")/../_harness/env.sh"

FN="dsba6910_${LAB_STUDENT_ID}_batch_ingest"

echo "== Lab 3 · Preflight =="
assert_success "raw/ sample CSV present (Lab 1)" \
  aws s3api head-object --bucket "$LAB_BUCKET" --key "$LAB_RAW_KEY"

echo
echo "== Lab 3 · Capability probes =="
probe "Lambda: list functions" aws lambda list-functions

echo
echo "== Lab 3 · Acceptance (function config + ingested data + manifest) =="
assert_success "Ingestion Lambda '$FN' exists" aws lambda get-function --function-name "$FN"
assert_eq "Lambda memory sized to 256 MB" "256" \
  "$(aws lambda get-function-configuration --function-name "$FN" --query MemorySize --output text 2>/dev/null)"
assert_eq "Lambda env var PIPELINE_STAGE=dev" "dev" \
  "$(aws lambda get-function-configuration --function-name "$FN" \
      --query 'Environment.Variables.PIPELINE_STAGE' --output text 2>/dev/null)"
assert_s3_object_exists "ingested JSONL landed"      "$LAB_BUCKET" "raw/ingested/events.jsonl"
assert_s3_object_exists "ingestion manifest landed"  "$LAB_BUCKET" "raw/ingested/_manifest.json"
assert_contains "manifest records the full extract row count" \
  "$(aws s3 cp "s3://${LAB_BUCKET}/raw/ingested/_manifest.json" - 2>/dev/null)" \
  "\"ingested_rows\": ${LAB_TOTAL_ROWS}"

summary
