#!/usr/bin/env bash
# Lab 8 acceptance test — Dimensional modeling on the lakehouse (Athena/Glue).
#
# NOTE: Redshift Serverless CANNOT be provisioned in the Learner Lab
# (CreateNamespace is denied — verified). This lab teaches the same data-modeling
# objectives (star schema, surrogate keys, partitioned fact) on Athena/Glue, which
# are fully supported. Redshift MPP / dist-sort keys are covered conceptually.
#
# Run:  LAB_STUDENT_ID=<your-id> ./test.sh

# shellcheck disable=SC1091
source "$(dirname "$0")/../_harness/env.sh"
# shellcheck disable=SC1091
source "$(dirname "$0")/../_harness/athena.sh"

DB="dsba6910_${LAB_STUDENT_ID}"

echo "== Lab 8 · Preflight =="
assert_success "Lab 2 table 'events_raw' exists" \
  aws glue get-table --database-name "$DB" --name events_raw

echo
echo "== Lab 8 · Capability note =="
probe "Glue Data Catalog reachable"          aws glue get-databases
echo "  (Redshift Serverless CreateNamespace is DENIED here — modeling done on Athena/Glue.)"

echo
echo "== Lab 8 · Acceptance (star schema built) =="
assert_eq "dim_zone has one row per clean zone" "$LAB_DISTINCT_ZONES" "$(athena_scalar "SELECT COUNT(*) FROM dim_zone" "$DB")"
assert_eq "dim_category has one row per payment type" "$LAB_DISTINCT_CATEGORIES"  "$(athena_scalar "SELECT COUNT(*) FROM dim_category" "$DB")"
assert_eq "fact_events holds the clean rows" "$LAB_CLEAN_ROWS" "$(athena_scalar "SELECT COUNT(*) FROM fact_events" "$DB")"
assert_eq "fact_events honours its grain (no duplicate record_id)" "0" \
  "$(athena_scalar "SELECT COUNT(*) - COUNT(DISTINCT record_id) FROM fact_events" "$DB")"
assert_s3_prefix_nonempty "fact_events partitioned Parquet output" "$LAB_BUCKET" "curated/fact_events/"
assert_success "star view v_star_summary exists" aws glue get-table --database-name "$DB" --name v_star_summary
assert_ge "v_star_summary returns rows" "$(athena_scalar "SELECT COUNT(*) FROM v_star_summary" "$DB")" 1

summary
