# Lab 9 — Data Cataloging & Lifecycle

**Course:** DSBA 6910 · **Week 9 (Domain 2)** · **CLO 4** · **DEA-C01:** D2 (2.2.x, 2.3.x)
**Estimated time:** 45–70 min · **Cost:** $0 locally (on AWS: crawler runtime + catalog storage)
**Prerequisite:** Lab 1 complete.

## The situation — New zones keep appearing, storage keeps growing

A new service area came online mid-quarter and no downstream table knows about it. Meanwhile finance has noticed the raw zone growing every night with nothing ever ageing out.

**Done when:** schema discovery is a job rather than a person editing DDL, the newly-appearing zone shows up without hand-editing, and old raw data tiers to cheaper storage on a documented schedule.

## Learning objectives

1. Use a **Glue crawler** to schedule schema discovery, and implement the inference step it performs.
2. Explain the technical catalog's role (schema-on-read metadata shared by Athena, Glue, EMR).
3. Apply an **S3 Lifecycle** policy to tier and expire data (cost + retention governance).
4. Reason about the data lifecycle: hot → warm → cold → deleted.

Produces **Pipeline Milestone M7** — a cataloged, lifecycle-managed lakehouse.

## Background

You've been *declaring* tables by hand (Labs 2, 8). At scale you instead point a **crawler** at S3 and it infers schemas, partitions, and formats, writing table definitions into the **Glue Data Catalog** so every engine can query them. Separately, **S3 Lifecycle** rules automate cost control — transitioning old data to cheaper storage classes and expiring it on a schedule — which is how you honor retention/compliance policy without manual cleanup.

## Steps

Set your environment:
```bash
source labs/_harness/env.sh
DB="dsba6910_${LAB_STUDENT_ID}"
CRAWLER="dsba6910_${LAB_STUDENT_ID}_raw_crawler"
ROLE_ARN="arn:aws:iam::$(aws sts get-caller-identity --query Account --output text):role/LabRole"
```

**1. Create a crawler** over the raw zone:
```bash
aws glue create-crawler --name "$CRAWLER" --role "$ROLE_ARN" --database-name "$DB" \
  --targets "{\"S3Targets\":[{\"Path\":\"s3://${LAB_BUCKET}/raw/events/\"}]}"
```

**2. Run it and watch the state** (`RUNNING → READY`):
```bash
aws glue start-crawler --name "$CRAWLER"
aws glue get-crawler --name "$CRAWLER" --query 'Crawler.State'      # repeat until READY
aws glue get-crawler --name "$CRAWLER" --query 'Crawler.LastCrawl.Status'
```

**3. Perform the inference the crawler describes.**

A crawler does four things: list the objects under its target, sample them, infer
a schema, and write a table into the catalog. The API above manages the first,
the scheduling, and the run state. The **inference** is the interesting part, and
here you implement it yourself:

```bash
python3 labs/lab09-catalog-lifecycle/infer_schema.py \
  --bucket "$LAB_BUCKET" --prefix "raw/events/" \
  --database "$DB" --table trips
```

Read `infer_schema.py` before you run it — it is about 60 lines. Notice two
things it makes visible that a managed crawler hides:

- **The type of a column is a guess made from a sample.** It reads at most 1,000
  rows. A column that is integral for the first thousand rows and decimal on row
  1,001 gets catalogued as `bigint`, and the bad rows read back as `NULL`. This
  is a real and common production failure.
- **Nothing is read, moved, or rewritten.** The output is metadata pointing at
  files that were already there.

**4. See what was cataloged:**
```bash
aws glue get-table --database-name "$DB" --name trips --query 'Table.StorageDescriptor.Columns'
athena_scalar "SELECT COUNT(*) FROM trips" "$DB"
```
You can now query the raw CSV in SQL without having written a `CREATE TABLE`.

**5. Apply an S3 Lifecycle policy** (tier to Infrequent Access at 30 days, expire at 365):
```bash
aws s3api put-bucket-lifecycle-configuration --bucket "$LAB_BUCKET" --lifecycle-configuration '{
  "Rules":[{"ID":"raw-tiering-and-expiry","Filter":{"Prefix":"raw/"},"Status":"Enabled",
    "Transitions":[{"Days":30,"StorageClass":"STANDARD_IA"}],"Expiration":{"Days":365}}]}'
aws s3api get-bucket-lifecycle-configuration --bucket "$LAB_BUCKET"
```

## Your call

The lifecycle rule here tiers at 30 days and expires at 365. **Choose your own thresholds and justify them** against a retention requirement you state explicitly. 'It seemed reasonable' is not a requirement.

Record your decision and reasoning in your capstone notes — the architecture-decision report is built from these.

## Self-check ✅

```bash
./test.sh
```
Expected: `7 passed, 0 failed` (crawler ran SUCCEEDED, trips table with >=9 inferred columns, lifecycle with IA transition).

## Cleanup & cost

The crawler has no idle cost; delete it when done: `aws glue delete-crawler --name "$CRAWLER"`. The lifecycle policy is free and safe to leave. **Stop** the emulator between sessions: `./labs/_harness/ministack.sh down`.

## Submit

Submit `./test.sh` output (**7 passed**) and the inferred column list from step 3.

> **Reflection (graded):** Compare the crawler-inferred `trips` schema to the hand-written `events_raw` from Lab 2. What did the crawler get right, what would you override, and when is a hand-declared schema still the better choice?
