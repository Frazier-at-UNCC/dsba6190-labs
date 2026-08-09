# Lab 2 — Data on S3: Formats, Serialization & Cloud SQL with Athena

**Course:** DSBA 6910 · **Week 2 (Foundations)** · **CLO 1, CLO 4** · **DEA-C01:** D1 (1.2.6), D2 (2.4.5), D3 (3.2.3)
**Estimated time:** 60–90 min · **Cost:** $0 locally (on AWS: Athena bills by bytes scanned — the point of the lab)
**Prerequisite:** Lab 1 complete (the source extract landed in your data-lake bucket).

## The situation — The analysts are waiting

The analytics lead wants revenue by zone. Right now that means opening the extract in a spreadsheet, which takes minutes and fails past a million rows. She also mentions, in passing, that the totals 'never quite match' what operations reports — nobody has checked why.

**Done when:** the extract is queryable in SQL without loading it anywhere, you can state exactly how many rows are unusable and why, and a repeat query reads a fraction of the bytes the first one did.

## Learning objectives

1. Query data directly on S3 with **Amazon Athena** using **schema-on-read** (no servers, no loading).
2. Register table metadata in the **AWS Glue Data Catalog**.
3. Convert row-based **CSV** to columnar **Parquet** with a transformation job.
4. Measure *why* columnar + compression matters — on your own million-row extract.

This produces **Pipeline Milestone M0 → curated Parquet**, feeding every downstream lab.

## Background — row vs columnar

| | CSV (row-based) | Parquet (columnar) |
|---|---|---|
| Layout | whole rows together | each column together |
| Read `SELECT amount` | must read every column | reads only that column |
| Compression | poor (mixed types per row) | excellent (like values adjacent) |
| Good for | interchange, small data | analytics scans at scale |

Athena bills by **bytes scanned**, so converting to Parquet is both faster *and* cheaper. Running locally you are not billed, but the bytes are real and you will measure them.

## Setup

Load the harness and your identifier (from Lab 1):
```bash
source labs/_harness/env.sh
export LAB_STUDENT_ID=<your-ninernet-id>
```
All Athena output goes to `s3://dsba6910-<id>-datalake/athena-results/`, so no extra workgroup configuration is needed.

## Steps

```bash
DB="dsba6910_${LAB_STUDENT_ID}"
```

**1. Create a database** (a namespace in the Glue Data Catalog):
```bash
glue_database "$DB"
aws glue get-database --name "$DB"
```

> **Why not `CREATE DATABASE` in Athena?** Because that statement is not really a
> query — Athena forwards it to the Glue Data Catalog, a completely separate
> service. Calling Glue directly keeps the seam visible: **Athena is compute,
> Glue is metadata, S3 is storage.** They scale, fail, and get billed
> independently, and confusing the three is the most common source of "why is my
> table gone / empty / stale" problems.

**2. Register the raw CSV as an external table** (schema-on-read — the data doesn't move).
Your dataset's column names are not your neighbour's, so the harness exports them for you:
```bash
echo "$LAB_COL_ID  $LAB_COL_ZONE  $LAB_COL_AMOUNT"   # your schema's role columns

glue_register_table "$DB" events_raw "s3://${LAB_BUCKET}/raw/events/" csv \
  "${LAB_COL_ID}:bigint,${LAB_COL_START}:string,${LAB_COL_END}:string,\
${LAB_COL_QUANTITY}:double,${LAB_COL_AMOUNT}:double,${LAB_COL_CATEGORY}:string,\
${LAB_COL_ZONE}:string,${LAB_COL_TEXT}:string"
```
Nothing was copied or converted. You described bytes that already existed.

**3. Query it, then look at what actually arrived:**
```bash
athena_scalar "SELECT COUNT(*) FROM events_raw" "$DB"
athena_scalar "SELECT COUNT(DISTINCT ${LAB_COL_ID}) FROM events_raw" "$DB"
athena_scalar "SELECT COUNT(*) FROM events_raw WHERE ${LAB_COL_ZONE} IS NULL OR ${LAB_COL_ZONE} = ''" "$DB"
athena_scalar "SELECT COUNT(*) FROM events_raw WHERE TRY_CAST(${LAB_COL_START} AS TIMESTAMP) IS NULL" "$DB"
```
The row count and the distinct-id count do not match, and some rows have no zone
and an unreadable timestamp. That is the extract you were given, not a mistake in
the lab. Compare your numbers against `labs/_data/manifest.json`.

> **Quote your SQL with double quotes.** Anything containing `${LAB_COL_…}` must be
> in **double** quotes. Single quotes skip the substitution silently and the query
> runs against a column literally named `${LAB_COL_ZONE}` — you get an empty
> result rather than an error.

**4. Convert the whole dataset to Parquet.** This rewrites every row, so it is a
transformation job, not a query — `bulk_convert` reads the source, writes columnar
Parquet, and registers the table:
```bash
bulk_convert "$DB" events_parquet \
  "s3://${LAB_BUCKET}/raw/events/" "s3://${LAB_BUCKET}/curated/events_parquet/"
```

> **Why not `athena_ctas` here?** Because a query API has to send every result row
> back to you. For an aggregate that is nothing; for a million-row copy it is the
> whole dataset travelling as JSON — about **74 seconds versus 2**. Use
> `athena_ctas` when the query *reduces*, and `bulk_convert` when it does not.

**5. Compare the layouts.** Look at what each format put on disk:
```bash
aws s3 ls "s3://${LAB_BUCKET}/raw/events/"
aws s3 ls "s3://${LAB_BUCKET}/curated/events_parquet/"
```
Same rows, roughly **a quarter of the bytes**. Parquet stores values by column, so
like sits beside like and compresses well, and a query touching 2 of 9 columns
reads about 2/9 of the data instead of all of it. Write both numbers down — you
will need them for your capstone's cost analysis.

**6. Partition for pruning.** Pass a partition column as the last argument:
```bash
bulk_convert "$DB" events_partitioned \
  "s3://${LAB_BUCKET}/raw/events/" "s3://${LAB_BUCKET}/curated/events_partitioned/" \
  "${LAB_COL_CATEGORY}"

aws s3 ls "s3://${LAB_BUCKET}/curated/events_partitioned/"
```
You will see one directory per category value. The value lives in the **path**, not
inside the files, so a `WHERE` on it can skip whole directories unopened:
```bash
athena_scalar "SELECT COUNT(*) FROM events_partitioned WHERE ${LAB_COL_CATEGORY}='${LAB_SAMPLE_CATEGORY}'" "$DB"
```

**7. Build a serving table, and keep the defects out of it.** This one *does*
reduce — one row per zone — so it is an `athena_ctas`:
```bash
athena_ctas "$DB" v_zone_metrics "s3://${LAB_BUCKET}/curated/v_zone_metrics/" \
  "SELECT ${LAB_COL_ZONE},
          COUNT(*)                                   AS events,
          ROUND(AVG(${LAB_COL_AMOUNT}), 2)           AS avg_amount,
          ROUND(SUM(${LAB_COL_AMOUNT}), 2)           AS total_revenue
     FROM events_raw
    WHERE ${LAB_COL_ZONE} IS NOT NULL
      AND ${LAB_COL_ZONE} <> ''
      AND ${LAB_COL_AMOUNT} >= 0
      AND TRY_CAST(${LAB_COL_START} AS TIMESTAMP) IS NOT NULL
    GROUP BY ${LAB_COL_ZONE}"
```
A serving layer should not hand downstream consumers rows you already know are
wrong. Deciding *which* rows those are is a judgement call — see below.

> **Materialized table vs. view.** On AWS you could make this a *view* — a saved
> query, recomputed on every read, always current, costing compute each time.
> Here it is **materialized**: computed once and stored, so reads are cheap but the
> data is a snapshot that goes stale when the source changes. Freshness against
> read cost is the central design decision of a serving layer, and you will make
> it again in Lab 12.

## Your call

This lab partitions by the category column because it is low-cardinality and analysts filter on it. **Name one other column in your extract that would be a defensible partition key, and one that would be a bad one**, and say what the bad one would do to file count and query planning.

Record your decision and reasoning in your capstone notes — the architecture-decision report is built from these.

## Self-check ✅

```bash
./test.sh
```
Expected tail:
```
  15 passed, 0 failed  (probes: 2 allowed, 0 denied/error)
```

## Cleanup & cost

Athena scanned only a few KB — effectively free. Keep the tables and the `curated/events_parquet/` data for later labs. **Stop** the emulator when done: `./labs/_harness/ministack.sh down`.

## Submit

Submit `./test.sh` output (**15 passed**) **and** the two `aws s3 ls` listings from
step 5, with a sentence on what the file layouts tell you.

> **Reflection (graded):** Running locally, you are not billed for bytes scanned —
> but the physics are unchanged. For a 500 GB table where analysts usually query 3
> of 40 columns, explain why Parquet changes the economics on real Athena.
> Estimate the scan-cost ratio against CSV and justify your estimate. Then say
> what partitioning by date would add on top of that, and when it would *not* help.
