#!/usr/bin/env bash
# Lab 12 acceptance test — Serving & analyzing data (Athena views + DataBrew).
#
# Run:  LAB_STUDENT_ID=<your-id> ./test.sh
#
# RED before the lab: no serving tables. GREEN: a reusable serving layer exists
# over the star schema, ranked, and profiled for data quality.

# shellcheck disable=SC1091
source "$(dirname "$0")/../_harness/env.sh"
# shellcheck disable=SC1091
source "$(dirname "$0")/../_harness/athena.sh"

DB="dsba6910_${LAB_STUDENT_ID}"

echo "== Lab 12 · Preflight =="
assert_success "star-schema fact_events exists (Lab 8)" \
  aws glue get-table --database-name "$DB" --name fact_events

echo
echo "== Lab 12 · Capability probes =="
probe "Glue Data Catalog: list serving tables" aws glue get-tables --database-name "$DB"

echo
echo "== Lab 12 · Acceptance (serving layer + ranking + profile) =="
assert_success "serving table 'v_zone_summary' exists" \
  aws glue get-table --database-name "$DB" --name v_zone_summary
assert_eq "serving table has one row per zone" "$LAB_DISTINCT_ZONES" \
  "$(athena_scalar "SELECT COUNT(*) FROM v_zone_summary" "$DB")"
assert_success "ranking table 'v_zone_rank' exists" \
  aws glue get-table --database-name "$DB" --name v_zone_rank
assert_eq "top zone by revenue has rank 1" "1" \
  "$(athena_scalar "SELECT revenue_rank FROM v_zone_rank ORDER BY revenue DESC LIMIT 1" "$DB")"
assert_success "profile table 'v_zone_profile' exists" \
  aws glue get-table --database-name "$DB" --name v_zone_profile
assert_eq "profile counts every serving row" "$LAB_DISTINCT_ZONES" \
  "$(athena_scalar "SELECT row_count FROM v_zone_profile" "$DB")"
assert_eq "profile finds no null zones" "0" \
  "$(athena_scalar "SELECT null_zones FROM v_zone_profile" "$DB")"

summary
