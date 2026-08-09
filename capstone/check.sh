#!/usr/bin/env bash
# Capstone acceptance check — verifies a COMPLETE end-to-end pipeline exists.
# Run before submitting your capstone:
#   export LAB_STUDENT_ID=<you>   (env.sh points the CLI at the local emulator)
#   ./check.sh
# A green result is NECESSARY but NOT SUFFICIENT — the report + defense carry the judgment.

# shellcheck disable=SC1091
source "$(dirname "$0")/../labs/_harness/env.sh"
# shellcheck disable=SC1091
source "$(dirname "$0")/../labs/_harness/athena.sh"

DB="dsba6910_${LAB_STUDENT_ID}"
ID="$LAB_STUDENT_ID"

echo "== Capstone · Storage & hardening (Labs 1-2) =="
assert_eq "data-lake versioning enabled" "Enabled" \
  "$(aws s3api get-bucket-versioning --bucket "$LAB_BUCKET" --query Status --output text 2>/dev/null)"
assert_success "default encryption on" aws s3api get-bucket-encryption --bucket "$LAB_BUCKET"
assert_s3_object_exists "raw zone populated" "$LAB_BUCKET" "$LAB_RAW_KEY"
assert_s3_prefix_nonempty "curated zone has Parquet" "$LAB_BUCKET" "curated/"

echo
echo "== Capstone · Ingestion (Labs 3-4) =="
assert_s3_object_exists "batch ingestion output landed" "$LAB_BUCKET" "raw/ingested/events.jsonl"
assert_ge "a Kinesis stream exists (streaming)" \
  "$(aws kinesis list-streams --query "length(StreamNames[?contains(@,'${ID}')])" --output text 2>/dev/null)" 1

echo
echo "== Capstone · Transformation & orchestration (Labs 5-6) =="
assert_ge "a Glue Spark job exists" \
  "$(aws glue get-jobs --query "length(Jobs[?contains(Name,'${ID}')])" --output text 2>/dev/null)" 1
assert_ge "a Step Functions workflow exists" \
  "$(aws stepfunctions list-state-machines --query "length(stateMachines[?contains(name,'${ID}')])" --output text 2>/dev/null)" 1

echo
echo "== Capstone · IaC, modeling & cataloging (Labs 7-9) =="
assert_ge "an IaC (CloudFormation) stack exists" \
  "$(aws cloudformation list-stacks --stack-status-filter CREATE_COMPLETE UPDATE_COMPLETE \
       --query "length(StackSummaries[?contains(StackName,'${ID}')])" --output text 2>/dev/null)" 1
assert_eq "dimensional model fact_events loaded" "$LAB_CLEAN_ROWS" \
  "$(athena_scalar "SELECT COUNT(*) FROM fact_events" "$DB")"
assert_eq "fact_events honours its grain" "0" \
  "$(athena_scalar "SELECT COUNT(*) - COUNT(DISTINCT record_id) FROM fact_events" "$DB")"
assert_ge "raw zone carries a real dataset (>= 10 MB)" \
  "$(aws s3api head-object --bucket "$LAB_BUCKET" --key "$LAB_RAW_KEY" \
      --query 'ContentLength' --output text 2>/dev/null)" 10000000
assert_success "an S3 Lifecycle policy is set" aws s3api get-bucket-lifecycle-configuration --bucket "$LAB_BUCKET"

echo
echo "== Capstone · Serving, monitoring & security (Labs 12-14) =="
assert_success "a serving view exists" aws glue get-table --database-name "$DB" --name v_zone_summary
assert_ge "a CloudWatch alarm exists" \
  "$(aws cloudwatch describe-alarms --alarm-name-prefix "dsba6910-${ID}" --query 'length(MetricAlarms)' --output text 2>/dev/null)" 1
assert_success "a customer-managed KMS key exists" aws kms describe-key --key-id "alias/dsba6910-${ID}"
assert_ge "a Secrets Manager secret exists" \
  "$(aws secretsmanager list-secrets --query "length(SecretList[?contains(Name,'${ID}')])" --output text 2>/dev/null)" 1

echo
echo "== Capstone · AI capability (Labs 10-11) — verify separately =="
echo "  NOTE: the vector store + RAG run in a notebook; confirm with their python check.py."

summary
