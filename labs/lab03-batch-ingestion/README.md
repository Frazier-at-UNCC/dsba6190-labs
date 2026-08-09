# Lab 3 — Batch Ingestion with AWS Lambda

**Course:** DSBA 6910 · **Week 3 (Domain 1)** · **CLO 2** · **DEA-C01:** D1 (1.1.2–1.1.4, 1.1.6)
**Estimated time:** 50–70 min · **Cost:** $0 locally (on AWS: a few Lambda invocations)
**Prerequisite:** Lab 1 complete.

## The situation — Nobody knows if last night ran

The nightly extract sometimes does not arrive, and the first anyone hears of it is a stale dashboard two days later. Operations wants the landing step to be a job that records what it did — not a person remembering to check.

**Done when:** ingestion runs on demand, writes its output in a format downstream steps can read, and leaves a manifest that answers 'did last night run, and how much did it move?' without opening the data.

## Learning objectives

1. Contrast batch vs streaming ingestion and ETL vs ELT.
2. Deploy an **AWS Lambda** ingestion function with an execution role.
3. Ingest a source file and land it in the raw zone in a standard format (JSON Lines).
4. Describe how an **S3 Event Notification** turns this into an event-driven pipeline.

Produces **Pipeline Milestone M1** — a batch source ingested.

## Background

**Batch ingestion** moves data in discrete units (a file, a table snapshot) on a schedule or trigger. A tiny, cheap **Lambda** is ideal for lightweight ingestion: no servers, pay-per-invocation, and it can be triggered by a schedule (EventBridge), an event (S3), or an API call. Here the Lambda reads the source CSV and writes newline-delimited JSON to `raw/ingested/` — a normalized landing format downstream jobs can consume.

## Steps

```bash
source labs/_harness/env.sh
export LAB_STUDENT_ID=<your-ninernet-id>
BUCKET="dsba6910-${LAB_STUDENT_ID}-datalake"
FN="dsba6910_${LAB_STUDENT_ID}_batch_ingest"
ROLE_ARN="arn:aws:iam::$(aws sts get-caller-identity --query Account --output text):role/LabRole"
```

**1. Read** `src/handler.py` — note it uses only the standard library + boto3 (both in the Lambda runtime, so no packaging of dependencies).

**2. Package and deploy** the function, passing its execution role:
```bash
zip -j function.zip src/handler.py
aws lambda create-function --function-name "$FN" --runtime python3.12 \
  --role "$ROLE_ARN" --handler handler.handler --timeout 300 \
  --zip-file fileb://function.zip
aws lambda wait function-active-v2 --function-name "$FN"
```

**3. Invoke it** to run the ingestion:
```bash
aws lambda invoke --function-name "$FN" --cli-binary-format raw-in-base64-out \
  --cli-read-timeout 300 \
  --payload "{\"bucket\":\"$BUCKET\"}" out.json
cat out.json          # {"ingested_rows": ...}
aws s3 ls "s3://$BUCKET/raw/ingested/"
```

**4. Note the manifest + config.** The handler also writes `raw/ingested/_manifest.json` (row count, a revenue measure, and the `PIPELINE_STAGE`) — provenance metadata real pipelines keep — and reads its behavior from an **environment variable**, with **memory sized to 256 MB**. Inspect both:
```bash
aws lambda get-function-configuration --function-name "$FN" \
  --query '{Memory:MemorySize,Env:Environment.Variables}'
aws s3 cp "s3://$BUCKET/raw/ingested/_manifest.json" -
```

**5. Make it event-driven (in your notes / optional):** grant S3 permission to invoke the Lambda and add a bucket notification so dropping a file in a `landing/` prefix auto-triggers ingestion:
```bash
aws lambda add-permission --function-name "$FN" --statement-id s3invoke \
  --action lambda:InvokeFunction --principal s3.amazonaws.com --source-arn "arn:aws:s3:::$BUCKET"
# then put-bucket-notification-configuration mapping s3:ObjectCreated:* on prefix landing/ → this Lambda
```
Sketch how this differs from a scheduled (EventBridge cron) ingestion.

## Your call

The manifest here records source, target, row count and stage. **Decide what else belongs in it** so that six months from now you could answer 'was this run correct?' without the data. Add at least one field and justify it.

Record your decision and reasoning in your capstone notes — the architecture-decision report is built from these.

## Self-check ✅

```bash
./test.sh
```
Expected: `7 passed, 0 failed` (Lambda exists + correct memory/env config; JSONL + manifest landed; manifest row count correct).

## Cleanup & cost

Lambda has no idle cost; delete when done:
```bash
aws lambda delete-function --function-name "$FN"
```
**Stop** the emulator between sessions: `./labs/_harness/ministack.sh down`.

## Submit

Submit `./test.sh` output (**7 passed**) and the invoke response (`ingested_rows`).

> **Reflection (graded):** This Lambda ingests one known file. Give one concrete failure mode of Lambda-based batch ingestion as file size grows (think memory/timeout) and the AWS service you'd switch to when you hit it.
