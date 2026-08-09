# Lab 4 — Streaming Ingestion with Amazon Kinesis

**Course:** DSBA 6910 · **Week 4 (Domain 1)** · **CLO 2** · **DEA-C01:** D1 (1.1.1, 1.1.7, 1.1.9–1.1.12, 1.1.6)
**Estimated time:** 45–65 min · **Cost:** $0 locally (on AWS: ~$0.015/hr per provisioned shard)
**Prerequisite:** Lab 1 complete (the source extract landed in your data-lake bucket).

## The situation — Tomorrow's numbers are too late

Dispatch does not care about last night's extract; they need to see demand by zone as it happens so they can move capacity. That is a different ingestion shape from the nightly file, with different failure modes.

**Done when:** events flow through a stream, a consumer can replay them from the beginning after a restart, and you can explain what your partition key does to ordering and shard balance.

## Learning objectives

1. Contrast **bounded (batch)** vs **unbounded (streaming)** ingestion.
2. Create an **Amazon Kinesis Data Stream** and write records to it (a producer).
3. Read records back with a **shard iterator** (a consumer) and reason about ordering, partition keys, and **replay**.
4. Explain fan-in/fan-out and where a stream fits the pipeline.

> **Environment note (verified):** **Kinesis Data Streams and Firehose run locally**, including shards, iterators, retention changes and replay. **Amazon MSK (managed Kafka)** is emulated at the API level only — no broker actually starts — so Kafka is covered conceptually in lecture. The streaming *concepts* you exercise here (partition keys, shard iterators, at-least-once replay, retention windows) transfer directly to Kafka.

## Background — why streaming?

Batch ingestion moves data in chunks on a schedule; **streaming** moves each event as it happens. A stream is an ordered, replayable log split into **shards**. Producers `put` records keyed by a **partition key** (which decides the shard); consumers read with a **shard iterator** and can **replay** from the beginning (`TRIM_HORIZON`) — a superpower batch files don't have.

## Steps

Set your environment (from Lab 1):
```bash
source labs/_harness/env.sh
export LAB_STUDENT_ID=<your-ninernet-id>
BUCKET="dsba6910-${LAB_STUDENT_ID}-datalake"
STREAM="dsba6910_${LAB_STUDENT_ID}_trips"
```

**1. Create the stream** (one shard), then **configure it** — extend retention (so you can replay further back) and tag it for cost tracking:
```bash
aws kinesis create-stream --stream-name "$STREAM" --shard-count 1
aws kinesis wait stream-exists --stream-name "$STREAM"           # blocks until ACTIVE
aws kinesis increase-stream-retention-period --stream-name "$STREAM" --retention-period-hours 48
aws kinesis add-tags-to-stream --stream-name "$STREAM" --tags Project=DSBA6910,Course=CloudDataAnalytics
aws kinesis describe-stream-summary --stream-name "$STREAM" \
  --query 'StreamDescriptionSummary.{shards:OpenShardCount,retentionH:RetentionPeriodHours}'
```

**2. Produce records** — stream each raw trip in as JSON, keyed by pickup zone:
```bash
aws s3 cp "s3://${BUCKET}/raw/events/trips_sample.csv" - | tail -n +2 | \
while IFS=',' read -r id pu du pax dist fare pay zone notes; do
  aws kinesis put-record --stream-name "$STREAM" --partition-key "$zone" \
    --cli-binary-format raw-in-base64-out \
    --data "{\"record_id\":$id,\"zone\":\"$zone\",\"amount\":$fare}" >/dev/null
  echo "sent trip $id ($zone)"
done
```

**3. Consume records** — read from the start of the shard:
```bash
ITER=$(aws kinesis get-shard-iterator --stream-name "$STREAM" \
  --shard-id shardId-000000000000 --shard-iterator-type TRIM_HORIZON \
  --query ShardIterator --output text)
aws kinesis get-records --shard-iterator "$ITER" --limit 100 \
  --query 'Records[].PartitionKey'
```
You should see all 12 partition keys. **Replay** by requesting a fresh `TRIM_HORIZON` iterator — the records are still there (24 h retention).

**4. (Extension) Land the stream in S3 with Firehose.** In the console, create a Firehose delivery stream from this Kinesis stream to `s3://${BUCKET}/raw/trips_stream/`. Note the ~60 s delivery buffer — that latency is the batch/stream trade-off in action.

## Your call

This lab keys records by zone. **Decide whether that is the right partition key for your dataset** — check your manifest's `zone_counts`. If one zone dominates, say what happens to shard balance and what you would key on instead.

Record your decision and reasoning in your capstone notes — the architecture-decision report is built from these.

## Self-check ✅

```bash
./test.sh
```
Expected: `7 passed, 0 failed` — stream ACTIVE, 1 shard, 48h retention, tagged, ≥12 records readable, keyed by zone.

## Cleanup & cost ⚠️

A provisioned shard bills ~\$0.015/hr while it exists — **delete the stream when done**:
```bash
aws kinesis delete-stream --stream-name "$STREAM"
```
And **Stop** the emulator between sessions: `./labs/_harness/ministack.sh down`.

## Submit

Submit `./test.sh` output (**7 passed**) and the list of partition keys from step 3.

> **Reflection (graded):** We keyed records by `zone`. What happens to ordering and shard balance if 90% of trips come from one zone, and how would you re-key to fix it?
