#!/usr/bin/env bash
# Lab 2 acceptance test — formats, partitioning & cloud SQL with Athena.
#
# Run:  LAB_STUDENT_ID=<your-id> ./test.sh
#
# RED before the lab: no database, no tables. GREEN: the raw extract is
# queryable, converted to Parquet, partitioned, and a clean serving table exists.

# shellcheck disable=SC1091
source "$(dirname "$0")/../_harness/env.sh"
# shellcheck disable=SC1091
source "$(dirname "$0")/../_harness/athena.sh"

DB="dsba6910_${LAB_STUDENT_ID}"

echo "== Lab 2 · Preflight =="
assert_success "raw extract present (Lab 1)" \
  aws s3api head-object --bucket "$LAB_BUCKET" --key "$LAB_RAW_KEY"

echo
echo "== Lab 2 · Capability probes =="
probe "Athena: list workgroups"            aws athena list-work-groups
probe "Glue Data Catalog: get databases"   aws glue get-databases

echo
echo "== Lab 2 · Acceptance =="
assert_success "Glue database '$DB' exists" aws glue get-database --name "$DB"

echo "-- raw CSV (schema-on-read) --"
assert_eq "events_raw sees every landed row" "$LAB_TOTAL_ROWS" \
  "$(athena_scalar 'SELECT COUNT(*) FROM events_raw' "$DB")"

echo "-- the extract's defects are visible, not hidden --"
assert_eq "null ${LAB_COL_ZONE} rows found" "$LAB_NULL_ZONE_ROWS" \
  "$(athena_scalar "SELECT COUNT(*) FROM events_raw WHERE ${LAB_COL_ZONE} IS NULL OR ${LAB_COL_ZONE} = ''" "$DB")"
assert_eq "unparseable ${LAB_COL_START} rows found" "$LAB_BAD_TS_ROWS" \
  "$(athena_scalar "SELECT COUNT(*) FROM events_raw WHERE TRY_CAST(${LAB_COL_START} AS TIMESTAMP) IS NULL" "$DB")"
assert_eq "duplicate record_ids present" "$LAB_DUPLICATE_ROWS" \
  "$(athena_scalar "SELECT COUNT(*) - COUNT(DISTINCT ${LAB_COL_ID}) FROM events_raw" "$DB")"

echo "-- CSV -> Parquet conversion --"
assert_eq "events_parquet holds every row" "$LAB_TOTAL_ROWS" \
  "$(athena_scalar 'SELECT COUNT(*) FROM events_parquet' "$DB")"
assert_s3_prefix_nonempty "events_parquet Parquet files exist" "$LAB_BUCKET" "curated/events_parquet/"
assert_eq "Parquet is materially smaller than the CSV" "yes" \
  "$(python3 - <<'PY'
import boto3, os
s3 = boto3.client("s3")
b = os.environ["LAB_BUCKET"]
def size(prefix):
    total = 0
    for page in s3.get_paginator("list_objects_v2").paginate(Bucket=b, Prefix=prefix):
        total += sum(o["Size"] for o in page.get("Contents", []))
    return total
csv_bytes = size(os.environ["LAB_RAW_KEY"])
pq_bytes = size("curated/events_parquet/")
print("yes" if pq_bytes and csv_bytes and pq_bytes < csv_bytes * 0.6 else "no")
PY
)"

echo "-- partitioned Parquet (partition pruning) --"
assert_eq "events_partitioned holds every row" "$LAB_TOTAL_ROWS" \
  "$(athena_scalar 'SELECT COUNT(*) FROM events_partitioned' "$DB")"
assert_s3_prefix_nonempty "a ${LAB_COL_CATEGORY} partition directory exists" \
  "$LAB_BUCKET" "curated/events_partitioned/${LAB_COL_CATEGORY}=${LAB_SAMPLE_CATEGORY}/"
assert_eq "a partition filter returns fewer rows than the whole table" "yes" \
  "$(python3 -c "
whole = int('$(athena_scalar 'SELECT COUNT(*) FROM events_partitioned' "$DB")' or 0)
part  = int('$(athena_scalar "SELECT COUNT(*) FROM events_partitioned WHERE ${LAB_COL_CATEGORY}='${LAB_SAMPLE_CATEGORY}'" "$DB")' or 0)
print('yes' if 0 < part < whole else 'no')")"

echo "-- serving table with derived measures --"
assert_success "serving table v_zone_metrics exists" \
  aws glue get-table --database-name "$DB" --name v_zone_metrics
assert_eq "one row per clean ${LAB_COL_ZONE}" "$LAB_DISTINCT_ZONES" \
  "$(athena_scalar 'SELECT COUNT(*) FROM v_zone_metrics' "$DB")"
assert_eq "no defect rows leaked into the serving table" "0" \
  "$(athena_scalar "SELECT COUNT(*) FROM v_zone_metrics WHERE ${LAB_COL_ZONE} IS NULL OR ${LAB_COL_ZONE} = ''" "$DB")"

summary
