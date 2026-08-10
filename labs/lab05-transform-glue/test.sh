#!/usr/bin/env bash
# Lab 5 acceptance test — Transformation with AWS Glue (Spark) ETL.
#
# Run:  LAB_STUDENT_ID=<your-id> ./test.sh

# shellcheck disable=SC1091
source "$(dirname "$0")/../_harness/env.sh"
# shellcheck disable=SC1091
source "$(dirname "$0")/../_harness/athena.sh"

DB="dsba6910_${LAB_STUDENT_ID}"
JOB="dsba6910_${LAB_STUDENT_ID}_events_etl"

echo "== Lab 5 · Preflight =="
assert_success "raw/ sample CSV present (Lab 1)" \
  aws s3api head-object --bucket "$LAB_BUCKET" --key "$LAB_RAW_KEY"

echo
echo "== Lab 5 · Capability probes =="
probe "IAM: caller identity resolves" aws sts get-caller-identity
probe "Glue: jobs API reachable"      aws glue get-jobs

echo
echo "== Lab 5 · Acceptance (Glue Spark job config + two curated outputs) =="
assert_success "Glue job '$JOB' exists" aws glue get-job --job-name "$JOB"
assert_eq "job requests 2 workers (recorded config, not local parallelism)" "2" \
  "$(aws glue get-job --job-name "$JOB" --query 'Job.NumberOfWorkers' --output text 2>/dev/null)"
assert_eq "latest job run SUCCEEDED" "SUCCEEDED" \
  "$(aws glue get-job-runs --job-name "$JOB" --max-items 1 --query 'JobRuns[0].JobRunState' --output text 2>/dev/null)"
assert_s3_prefix_nonempty "by-zone Parquet output exists"    "$LAB_BUCKET" "curated/events_by_zone/"
assert_s3_prefix_nonempty "by-payment Parquet output exists" "$LAB_BUCKET" "curated/events_by_category/"

echo "-- validate the transformed data via Athena --"
assert_eq "events_by_zone has one row per clean zone" "$LAB_DISTINCT_ZONES" "$(athena_scalar "SELECT COUNT(*) FROM events_by_zone" "$DB")"
assert_eq "events_by_category has one row per payment type" "$LAB_DISTINCT_CATEGORIES"  "$(athena_scalar "SELECT COUNT(*) FROM events_by_category" "$DB")"

summary
