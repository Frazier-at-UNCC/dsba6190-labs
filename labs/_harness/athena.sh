#!/usr/bin/env bash
# DSBA 6910 — Athena helpers for lab tests/solutions.
# Requires env.sh (for LAB_BUCKET) to be sourced first.
#
# Query results and CTAS output are written under the semester data-lake bucket,
# so no separate workgroup result-location configuration is required.

ATHENA_RESULTS="${ATHENA_RESULTS:-s3://${LAB_BUCKET}/athena-results/}"

# _athena_wait <query-execution-id> -> echoes final state; returns 0 iff SUCCEEDED
_athena_wait() {
  local qid="$1" state reason
  local i
  for i in $(seq 1 60); do
    state=$(aws athena get-query-execution --query-execution-id "$qid" \
              --query 'QueryExecution.Status.State' --output text 2>/dev/null)
    case "$state" in
      SUCCEEDED) echo "SUCCEEDED"; return 0 ;;
      FAILED|CANCELLED)
        reason=$(aws athena get-query-execution --query-execution-id "$qid" \
                   --query 'QueryExecution.Status.StateChangeReason' --output text 2>/dev/null)
        echo "${state}: ${reason}"; return 1 ;;
    esac
    sleep 2
  done
  echo "TIMEOUT"; return 1
}

# athena_state "sql" [database] -> echoes final state; returns 0 iff SUCCEEDED
athena_state() {
  local sql="$1" db="${2:-}"
  local args=(--query-string "$sql" --result-configuration "OutputLocation=${ATHENA_RESULTS}")
  [ -n "$db" ] && args+=(--query-execution-context "Database=${db}")
  local qid
  qid=$(aws athena start-query-execution "${args[@]}" \
          --query QueryExecutionId --output text 2>/dev/null) || { echo "START_FAILED"; return 1; }
  _athena_wait "$qid"
}

# athena_scalar "sql" [database] -> echoes the single scalar result (row 2, col 1); empty on failure
athena_scalar() {
  local sql="$1" db="${2:-}"
  local args=(--query-string "$sql" --result-configuration "OutputLocation=${ATHENA_RESULTS}")
  [ -n "$db" ] && args+=(--query-execution-context "Database=${db}")
  local qid
  qid=$(aws athena start-query-execution "${args[@]}" \
          --query QueryExecutionId --output text 2>/dev/null) || return 1
  _athena_wait "$qid" >/dev/null || return 1
  aws athena get-query-results --query-execution-id "$qid" \
    --query 'ResultSet.Rows[1].Data[0].VarCharValue' --output text 2>/dev/null
}
