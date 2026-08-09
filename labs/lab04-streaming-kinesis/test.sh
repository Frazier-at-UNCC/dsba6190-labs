#!/usr/bin/env bash
# Lab 4 acceptance test — Streaming ingestion with Amazon Kinesis Data Streams.
#
# Run:  LAB_STUDENT_ID=<your-id> ./test.sh

# shellcheck disable=SC1091
source "$(dirname "$0")/../_harness/env.sh"

STREAM="dsba6910_${LAB_STUDENT_ID}_trips"

echo "== Lab 4 · Preflight =="
assert_success "raw/ sample CSV present (Lab 1)" \
  aws s3api head-object --bucket "$LAB_BUCKET" --key "$LAB_RAW_KEY"

echo
echo "== Lab 4 · Capability probes =="
probe "Kinesis: list streams"   aws kinesis list-streams
probe "Firehose: list streams"  aws firehose list-delivery-streams

echo
echo "== Lab 4 · Acceptance (stream config + records round-trip) =="
assert_eq "stream is ACTIVE" "ACTIVE" \
  "$(aws kinesis describe-stream-summary --stream-name "$STREAM" \
      --query 'StreamDescriptionSummary.StreamStatus' --output text 2>/dev/null)"
assert_eq "stream has 1 open shard" "1" \
  "$(aws kinesis describe-stream-summary --stream-name "$STREAM" \
      --query 'StreamDescriptionSummary.OpenShardCount' --output text 2>/dev/null)"
assert_eq "retention extended to 48h" "48" \
  "$(aws kinesis describe-stream-summary --stream-name "$STREAM" \
      --query 'StreamDescriptionSummary.RetentionPeriodHours' --output text 2>/dev/null)"
assert_contains "stream tagged Project=DSBA6910" \
  "$(aws kinesis list-tags-for-stream --stream-name "$STREAM" --query 'Tags' --output text 2>/dev/null)" \
  "DSBA6910"

# Read the shard and inspect records.
ITER=$(aws kinesis get-shard-iterator --stream-name "$STREAM" \
         --shard-id shardId-000000000000 --shard-iterator-type TRIM_HORIZON \
         --query ShardIterator --output text 2>/dev/null)
REC=""; KEYS=""
if [ -n "$ITER" ] && [ "$ITER" != "None" ]; then
  RESP=$(aws kinesis get-records --shard-iterator "$ITER" --limit "${LAB_STREAM_RECORDS:-500}" 2>/dev/null)
  REC=$(printf '%s' "$RESP" | grep -c '"SequenceNumber"')
  KEYS=$(printf '%s' "$RESP" | grep -o '"PartitionKey": "[^"]*"' | tr '\n' ' ')
fi
assert_ge "replayed records are readable" "${REC:-0}" "${LAB_STREAM_RECORDS:-500}"
assert_contains "records keyed by pickup zones (e.g. Uptown)" "$KEYS" "Uptown"

summary
