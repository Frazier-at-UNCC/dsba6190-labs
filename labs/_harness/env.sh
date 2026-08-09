#!/usr/bin/env bash
# DSBA 6910 — shared lab environment.
# Source this at the top of every test.sh and solution.sh.
#
# Labs run against a local MiniStack AWS emulator by default (LAB_TARGET=local).
# Nothing is provisioned in a real AWS account, no credentials expire, and the
# whole suite works offline once the image is pulled.
#
# Students set LAB_STUDENT_ID so resource names match the grader's expectations.

# Which backend the AWS CLI talks to: "local" (MiniStack) or "aws" (real account).
export LAB_TARGET="${LAB_TARGET:-local}"

if [ "$LAB_TARGET" = "local" ]; then
  # MiniStack serves every service on one port. The access key doubles as the
  # account id, so pinning it keeps all 14 labs in one shared account.
  export AWS_ENDPOINT_URL="${AWS_ENDPOINT_URL:-http://localhost:4566}"
  export AWS_ACCESS_KEY_ID="${AWS_ACCESS_KEY_ID:-000000000000}"
  export AWS_SECRET_ACCESS_KEY="${AWS_SECRET_ACCESS_KEY:-test}"
  export AWS_DEFAULT_REGION="${AWS_DEFAULT_REGION:-us-east-1}"
  # A stale profile or session token in the caller's shell would override the
  # dummy credentials above and send SigV4 to the wrong account.
  unset AWS_PROFILE AWS_SESSION_TOKEN
  # AWS CLI v2.30+ attaches a CRC64NVME checksum to every PutObject. MiniStack
  # only implements SHA256/SHA1/CRC32, so uploads fail with InvalidRequest until
  # the CLI is told to send a checksum only when the API actually requires one.
  export AWS_REQUEST_CHECKSUM_CALCULATION="${AWS_REQUEST_CHECKSUM_CALCULATION:-when_required}"
  export AWS_RESPONSE_CHECKSUM_VALIDATION="${AWS_RESPONSE_CHECKSUM_VALIDATION:-when_required}"
else
  export AWS_PROFILE="${AWS_PROFILE:-learnerlab}"
  export AWS_DEFAULT_REGION="${AWS_DEFAULT_REGION:-us-east-1}"
fi

# Student identifier — OVERRIDE before running (e.g. LAB_STUDENT_ID=jsmith42 ./test.sh)
export LAB_STUDENT_ID="${LAB_STUDENT_ID:-demo}"

# The semester-long data-lake bucket that the cumulative pipeline is built on.
# S3 names must be lowercase, 3–63 chars, globally unique.
export LAB_BUCKET="${LAB_BUCKET:-dsba6910-${LAB_STUDENT_ID}-datalake}"

# Role ARN passed to Glue/Lambda/Step Functions. Real AWS uses the Learner Lab's
# LabRole; locally any well-formed ARN is accepted.
if [ "$LAB_TARGET" = "local" ]; then
  export LAB_ROLE_ARN="${LAB_ROLE_ARN:-arn:aws:iam::000000000000:role/LabRole}"
fi

# Source the shared helpers relative to this file.
_HARNESS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# The source extract and its manifest. The manifest records ground truth about
# the generated data — row counts, distinct zones, how many rows carry each
# defect. Acceptance tests assert against these values instead of hardcoding
# numbers, so changing LAB_DATA_ROWS does not invalidate the suite.
export LAB_DATA_DIR="${LAB_DATA_DIR:-${_HARNESS_DIR}/../_data}"
# Which of the four source datasets this student chose in Week 1. Every lab and
# the capstone run against it; the manifest is what keeps the assertions honest
# when the zone and category counts differ between datasets.
export LAB_DATASET="${LAB_DATASET:-mobility}"
export LAB_DATA_CSV="${LAB_DATA_CSV:-${LAB_DATA_DIR}/events.csv}"
export LAB_MANIFEST="${LAB_MANIFEST:-${LAB_DATA_DIR}/manifest.json}"
export LAB_RAW_KEY="${LAB_RAW_KEY:-raw/events/events.csv}"

if [ -f "$LAB_MANIFEST" ]; then
  eval "$(python3 -c '
import json, os
m = json.load(open(os.environ["LAB_MANIFEST"]))
d = m["defects"]
pairs = [
    ("LAB_TOTAL_ROWS", m["total_rows"]),
    ("LAB_CLEAN_ROWS", m["clean_rows"]),
    ("LAB_DISTINCT_ZONES", m["distinct_zones_clean"]),
    ("LAB_DISTINCT_CATEGORIES", m["distinct_categories"]),
    ("LAB_DUPLICATE_ROWS", m["duplicate_rows"]),
    ("LAB_NULL_ZONE_ROWS", d["null_zone"]),
    ("LAB_BAD_TS_ROWS", d["malformed_started_at"]),
    ("LAB_NEG_AMOUNT_ROWS", d["negative_amount"]),
    ("LAB_LATE_ZONE", m["late_arriving_zone"]),
    ("LAB_CLIENT", m["client"]),
    ("LAB_EVENT", m["event"]),
    ("LAB_QUANTITY_UNIT", m["quantity_unit"]),
    # A real value from the chosen dataset category column, so tests can filter on
    # something that exists without hardcoding the vocabulary of one source.
    ("LAB_SAMPLE_CATEGORY", sorted(m["categories"])[0]),
]
# Each dataset has its own schema. The manifest publishes which column plays
# which role, so pipeline code can be written once against the roles instead of
# being rewritten for every source.
for role, column in m["roles"].items():
    pairs.append(("LAB_COL_" + role.upper(), column))
for key, value in pairs:
    print("export " + key + "=" + json.dumps(str(value)))
')"
  if [ -z "${LAB_TOTAL_ROWS:-}" ]; then
    echo "WARNING: ${LAB_MANIFEST} could not be read (stale format?)." >&2
    echo "         Regenerate it:  python3 ${LAB_DATA_DIR}/generate.py --dataset \$LAB_DATASET" >&2
  fi
fi
# shellcheck disable=SC1091
source "$_HARNESS_DIR/assert.sh"
# shellcheck disable=SC1091
source "$_HARNESS_DIR/s3.sh"
# shellcheck disable=SC1091
source "$_HARNESS_DIR/glue.sh"

# Fail fast with a useful message instead of 30 confusing connection errors.
if [ "$LAB_TARGET" = "local" ]; then
  if ! curl -fsS --max-time 3 "${AWS_ENDPOINT_URL}/_ministack/health" >/dev/null 2>&1; then
    printf '%s\n' \
      "ERROR: no MiniStack at ${AWS_ENDPOINT_URL}." \
      "Start it with:  ./labs/_harness/ministack.sh up" >&2
    exit 1
  fi
fi
