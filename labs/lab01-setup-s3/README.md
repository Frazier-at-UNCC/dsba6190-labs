# Lab 1 — Cloud Environment Setup & the S3 Data-Lake Foundation

**Course:** DSBA 6910 · **Week 1 (Foundations)** · **CLO 1** · **DEA-C01:** Foundations / Domain 1
**Estimated time:** 60–90 min · **Cost:** $0 locally (on AWS: a few KB in S3)

## The situation — Nothing has a home yet

Your client's operational system drops a large extract every night. Today it lands on a shared drive that three people have write access to, nobody can say which copy is current, and last quarter someone deleted a month of it by accident. Before any analysis happens, the data needs somewhere to live that is durable, private, and auditable.

**Done when:** the extract is landed in a governed bucket, an accidental overwrite is recoverable, and you can show an auditor that nothing is public.

## Learning objectives

By the end of this lab you will be able to:

1. Stand up the local cloud environment and confirm your identity, Region, and chosen dataset.
2. Create the S3 **data-lake** bucket and **harden** it: versioning, default encryption, block-public-access, and cost-allocation tags.
3. Lay out the five-zone structure (`raw/`, `curated/`, `scripts/`, `athena-results/`, `logs/`) the whole pipeline uses.
4. Land the source extract and **demonstrate object versioning**.

This produces **Pipeline Milestone M0** — the hardened foundation every later lab adds to.

## Before you start — how the lab environment works

Every lab in this course runs against **MiniStack**, an AWS emulator running in a
container on your own machine. The AWS CLI and `boto3` talk to it exactly as they
would talk to AWS — same commands, same API shapes — but nothing is provisioned in
a real account.

- Everything happens in **`us-east-1`**, the emulator's default Region.
- **No credentials to manage.** There is no key to copy, nothing expires, and no
  session to restart mid-lab.
- **No cost.** You cannot run up a bill, so you are free to experiment, break
  things, and re-run.
- Work is stored in the container. `ministack.sh reset` wipes everything back to
  empty, so treat your lab scripts — not the emulator — as the thing you keep.

## Background — why a "data lake" with zones?

A **data lake** is just object storage (Amazon S3) holding data in open file formats. We split it into **zones**:

- **`raw/`** — data exactly as ingested, never modified (your system of record).
- **`curated/`** — cleaned, converted, query-optimized data (you'll build this in Lab 2).

Keeping raw immutable means you can always reprocess. This zone pattern is the backbone of every pipeline you'll build.

## Setup — start the environment

1. Make sure **Docker is running**, then start the emulator:
   ```bash
   ./labs/_harness/ministack.sh up
   ./labs/_harness/ministack.sh status     # expect: "labs need: all present"
   ```
2. Install the Python dependencies the later labs use (once per machine):
   ```bash
   python3 -m venv .venv && source .venv/bin/activate
   pip install -r labs/requirements.txt
   ```
3. Set your identifier so your resource names match what the grader expects:
   ```bash
   export LAB_STUDENT_ID=<your-ninernet-id>     # e.g. jsmith42
   ```

That's the whole setup. `test.sh` and `solution.sh` source `_harness/env.sh`,
which points the AWS CLI at the emulator for you — you never run `aws configure`.

## Steps

Set a convenience variable first:
```bash
BUCKET="dsba6910-${LAB_STUDENT_ID}-datalake"
```

**1. Verify who and where you are.**
```bash
source labs/_harness/env.sh      # points the CLI at the emulator
aws sts get-caller-identity      # returns a 12-digit account id
echo "$AWS_DEFAULT_REGION"       # us-east-1
```
Every AWS API call is authenticated and Region-scoped, even locally — the account
id you see here is what namespaces the resources you are about to create.

**2. Create your data-lake bucket.** In `us-east-1`, `create-bucket` takes **no** `LocationConstraint`:
```bash
aws s3api create-bucket --bucket "$BUCKET"
```
> Bucket names are **globally unique** and lowercase. If taken, add a suffix and `export LAB_BUCKET=...` to match.

**3. Harden the bucket — this is what separates a data lake from a junk drawer.**
```bash
# a) Versioning — recover from bad overwrites/deletes
aws s3api put-bucket-versioning --bucket "$BUCKET" --versioning-configuration Status=Enabled

# b) Default encryption at rest (SSE-S3)
aws s3api put-bucket-encryption --bucket "$BUCKET" \
  --server-side-encryption-configuration \
  '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"},"BucketKeyEnabled":true}]}'

# c) Block ALL public access
aws s3api put-public-access-block --bucket "$BUCKET" \
  --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true

# d) Cost-allocation tags
aws s3api put-bucket-tagging --bucket "$BUCKET" \
  --tagging "TagSet=[{Key=Project,Value=DSBA6910},{Key=Course,Value=CloudDataAnalytics},{Key=Owner,Value=${LAB_STUDENT_ID}}]"
```
Confirm each: `get-bucket-versioning`, `get-bucket-encryption`, `get-public-access-block`, `get-bucket-tagging`.

**4. Lay out the zone structure** the whole pipeline will use:
```bash
for z in curated scripts athena-results logs; do
  printf '' | aws s3 cp - "s3://$BUCKET/$z/.keep"
done
```
(You now have `raw/`, `curated/`, `scripts/`, `athena-results/`, `logs/`.)

**5. Land the sample data — and demonstrate versioning** by uploading it twice:
```bash
aws s3 cp data/trips_sample.csv "s3://$BUCKET/raw/events/trips_sample.csv"
aws s3 cp data/trips_sample.csv "s3://$BUCKET/raw/events/trips_sample.csv"   # creates a 2nd version
aws s3api list-object-versions --bucket "$BUCKET" --prefix raw/events/trips_sample.csv \
  --query 'Versions[].[VersionId,LastModified]' --output table
```

**6. Look at the whole thing:**
```bash
aws s3 ls "s3://$BUCKET/" --recursive
```

## Your call

The five zones in this lab are one convention, not the only one. Some teams split `raw/` by source system, some by arrival date, some by both. **Choose your prefix layout and write one sentence defending it** — specifically, what does your layout make easy that a flat bucket makes hard?

Record your decision and reasoning in your capstone notes — the architecture-decision report is built from these.

## Self-check ✅

```bash
./test.sh
```
Expected tail:
```
  17 passed, 0 failed  (probes: 1 allowed, 0 denied/error)
```
The checks cover identity/region, all four hardening settings, the five zones, and that versioning actually produced multiple versions. A failed line names exactly what's missing.

## Cleanup & cost

This lab stores a few KB — cost is negligible — and Lab 2 builds directly on this bucket, so **keep it**. Always **Stop** the emulator when you finish a session: `./labs/_harness/ministack.sh down`. (A full teardown at end of term: `aws s3 rb "s3://dsba6910-${LAB_STUDENT_ID}-datalake" --force`.)

## Submit

Submit the output of `./test.sh` showing **17 passed, 0 failed**, plus your bucket URI.

> **Reflection (graded with the lab):** (a) Why keep a raw zone that you never query directly — give one concrete scenario where an immutable raw zone saves you. (b) You enabled versioning *and* a lifecycle mindset. What's the cost risk of versioning on a high-churn prefix, and how would you bound it?
