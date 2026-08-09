# Lab 5 — Distributed Transformation with AWS Glue (Spark)

**Course:** DSBA 6910 · **Week 5 (Domain 1)** · **CLO 3** · **DEA-C01:** D1 (1.2.1, 1.2.3, 1.2.5, 1.2.7), 1.4.10
**Estimated time:** 55–80 min · **Cost:** $0 locally (on AWS: DPU-hours — the most expensive lab to run for real)
**Prerequisite:** Lab 1 complete (the source extract landed in your data-lake bucket).

## The situation — The summary has to rebuild nightly

The zone summary now has to be rebuilt every night over the full extract. The analyst's laptop script takes 40 minutes and ran out of memory last week. It also, quietly, has been averaging over rows that carry negative amounts.

**Done when:** a distributed job rebuilds the aggregates over the whole extract, the defects are handled deliberately rather than ignored, and you can say what the job actually cost to run.

## Learning objectives

1. Explain the distributed (Spark) processing model — partitions, transformations, and why it scales.
2. Author a **Glue Spark ETL** job that reads raw data, derives new fields, and aggregates.
3. Run the job with an **execution role** and monitor it to completion.
4. Land a query-optimized Parquet result in the curated zone (**Pipeline Milestone M3**).

## Background — why Spark / Glue?

Athena (Lab 2) is great for SQL over S3, but real pipelines need programmatic, multi-step transformations that scale to huge data. **Apache Spark** distributes work across workers; **AWS Glue** runs Spark **serverless** — you supply a script and a role, and AWS provisions the cluster for the run only. You pay per **DPU-hour**, so keep worker counts and run times small (we use 2 × G.1X).

> **Environment note (verified):** This lab runs a **real Apache Spark job** inside the official `amazon/aws-glue-libs` container — the same image AWS publishes for local Glue development. The first run pulls **~5.5 GB**; pull it ahead of time with `docker pull amazon/aws-glue-libs:glue_libs_4.0.0_image_01`. A job still needs an execution role ARN passed to it, exactly as on AWS.

> **Watch for this:** Spark commits output by writing into a `_temporary/` staging
> directory and then "renaming" it into place. On object storage a rename is a
> *copy*, and the staged files are not always cleaned up — leaving a second,
> identical copy of your Parquet under the same prefix. Any query over that
> prefix then reads your data twice. This is the well-known S3 commit problem;
> Step 6 below removes the staging directory explicitly.

## The transformation

`scripts/events_etl.py` reads `raw/events/`, derives `duration_min`, and writes TWO curated Parquet aggregates: **by `zone`** (`curated/events_by_zone/`) and **by `category`** (`curated/events_by_category/`). You then register both as Athena tables to validate the results.

## Steps

Set your environment (from Lab 1):
```bash
source labs/_harness/env.sh
export LAB_STUDENT_ID=<your-ninernet-id>
JOB="dsba6910_${LAB_STUDENT_ID}_events_etl"
ROLE_ARN="arn:aws:iam::$(aws sts get-caller-identity --query Account --output text):role/LabRole"
```

**1. Read the script** `scripts/events_etl.py` and make sure you understand each transformation.

**2. Upload the script to S3:**
```bash
aws s3 cp scripts/events_etl.py "s3://${LAB_BUCKET}/scripts/events_etl.py"
```

**3. Create the Glue job**, passing its execution role:
```bash
aws glue create-job \
  --name "$JOB" --role "$ROLE_ARN" --glue-version "4.0" \
  --number-of-workers 2 --worker-type G.1X \
  --command "Name=glueetl,ScriptLocation=s3://${LAB_BUCKET}/scripts/events_etl.py,PythonVersion=3" \
  --default-arguments "{\"--BUCKET\":\"${LAB_BUCKET}\",\"--job-language\":\"python\"}"
```

**4. Run it and capture the run id:**
```bash
RUN_ID=$(aws glue start-job-run --job-name "$JOB" --query JobRunId --output text)
```

**5. Watch it** (repeat until `SUCCEEDED` — expect a few minutes):
```bash
aws glue get-job-run --job-name "$JOB" --run-id "$RUN_ID" --query 'JobRun.JobRunState' --output text
```
You can also watch logs live in the **Glue console → Jobs → Runs**, and in **CloudWatch Logs** (you'll use these in Lab 13).

**6. Clean up Spark's staging directory.**

Look at what the job actually left behind:
```bash
aws s3 ls "s3://${LAB_BUCKET}/curated/events_by_zone/" --recursive
```
Alongside your `part-00000-….snappy.parquet` there is a `_temporary/` tree holding
a second, identical copy. Spark writes there first and "renames" on commit — but a
rename on object storage is a copy, and the staging copy survives. Leave it and
every query over this prefix reads your data **twice**:
```bash
s3_purge_prefix "$LAB_BUCKET" "curated/events_by_zone/_temporary/"
s3_purge_prefix "$LAB_BUCKET" "curated/events_by_category/_temporary/"
```
> Note this uses `s3_purge_prefix`, not `aws s3 rm`. Your bucket is **versioned**
> (Lab 1), so a normal delete only writes a delete marker and leaves the bytes —
> still billable, and still visible to an engine that scans the prefix.

**7. Register the outputs and query them** (reusing your Lab 2 database):
```bash
DB="dsba6910_${LAB_STUDENT_ID}"
glue_register_table "$DB" events_by_zone \
  "s3://${LAB_BUCKET}/curated/events_by_zone/" parquet \
  "zone:string,events:bigint,avg_amount:double,total_revenue:double,avg_duration_min:double"

athena_state "SELECT * FROM events_by_zone ORDER BY total_revenue DESC" "$DB"
```
Confirm you get **11** rows, not 22. If you see doubles, step 6 didn't run.

## Your call

The reference job *drops* every defect class. That is one policy of three: drop, correct, or quarantine. **Choose a policy per defect class for your dataset and defend it.** Dropping negative amounts hides refunds; keeping them corrupts averages. There is no free answer.

Record your decision and reasoning in your capstone notes — the architecture-decision report is built from these.

## Self-check ✅

```bash
./test.sh
```
Expected: `8 passed, 0 failed` — the job (2 workers) ran to SUCCEEDED and wrote TWO curated aggregates (by zone -> 11 rows, by payment type -> 2 rows), both validated via Athena.

## Cleanup & cost ⚠️

Unlike Athena, **Glue jobs cost real DPU-hours**. Good habits:
- Keep `--number-of-workers` small (2) for this dataset.
- Don't re-run needlessly.
- Delete the job when finished for the term: `aws glue delete-job --job-name "$JOB"`.
- Always **Stop** the emulator between sessions: `./labs/_harness/ministack.sh down`.

## Submit

Submit `./test.sh` output (**8 passed**) and your `SELECT * FROM events_by_zone` results.

> **Reflection (graded):** This dataset fits in memory on one machine — Spark is overkill here. Describe the data volume/velocity point at which a Glue Spark job becomes the *right* tool over an Athena CTAS, and name one signal you'd watch to know you've crossed it.
