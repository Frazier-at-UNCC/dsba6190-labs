# DSBA 6910 — Hands-on Labs (TDD against a local cloud emulator)

Every lab in this course is **test-driven**: it ships with an executable acceptance
test that must pass before the handout is considered done. The labs run against
**MiniStack**, an open-source AWS emulator that runs on the student's own machine.
Nothing is provisioned in a real AWS account: there are no credentials to refresh,
no budget to blow, no service allowlist to work around, and the whole suite works
offline once the images are pulled.

## What's in each lab folder

| File | Audience | Purpose |
|---|---|---|
| `README.md` | **Students** | The handout — objectives, steps, self-check, cleanup. Export this to Canvas. |
| `test.sh` | Students + instructor | Acceptance test. Students run it to self-check; it's also the grader's oracle. |
| `solution.sh` | **Instructor only** | Reference solution that drives `test.sh` to GREEN. *Do not distribute.* |
| `data/` | Students | Fixture data, where a lab needs it. |

Shared harness lives in [`_harness/`](_harness/):

- `ministack.sh` — start/stop/reset the emulator (`up`, `down`, `reset`, `status`, `logs`).
- `env.sh` — points the AWS CLI at the emulator, pins the region, derives the
  semester bucket name from `LAB_STUDENT_ID`, and sources the helpers below.
- `assert.sh` — assertion helpers (`assert_success`, `assert_eq`, `assert_s3_*`) and a
  **`probe`** function that records whether an operation is available *without*
  failing the suite.
- `glue.sh` — `glue_database`, `glue_register_table`, `bulk_convert`, and
  `athena_ctas` (see [Working with the catalog](#working-with-the-catalog)).
- `s3.sh` — `s3_purge_prefix`, which permanently removes every object *version*
  under a prefix.
- `athena.sh` — run Athena queries and read scalar results from the CLI.
- `materialize.py` — the engine behind `athena_ctas` (query results that reduce).
- `convert.py` — the engine behind `bulk_convert` (whole-dataset format conversion).
- `../_data/generate.py` — produces your chosen extract and its manifest.

## Choose your dataset (Week 1, once)

Four Charlotte businesses, four **different schemas** — different column names,
different column counts, different units. You pick one in Week 1 and carry it
through every lab and the capstone, which means no classmate's SQL runs unchanged
against your data.

| `LAB_DATASET` | Client | One row is | Physical measure |
|---|---|---|---|
| `mobility` | Queen City Mobility | a rideshare trip | miles |
| `energy` | Carolina Charge Network | a charging session | kWh |
| `logistics` | Piedmont Parcel | a parcel delivery | kilograms |
| `health` | Mecklenburg Community Clinics | a clinic visit | minutes |

```bash
python3 labs/_data/generate.py --list      # see the options
export LAB_DATASET=energy                  # put this in your shell profile
```

What the four share is a set of **roles**: every feed identifies its events,
stamps start and end, measures something physical, charges money, classifies the
event, locates it, and carries operator free text. The harness reads your
dataset's manifest and publishes the mapping as `LAB_COL_ID`, `LAB_COL_ZONE`,
`LAB_COL_AMOUNT`, and so on, so the reference solutions work against any of the
four. Recognising those roles in an unfamiliar schema is the transferable skill.

## Your data is big, and it is dirty — on purpose

The extract is about **a million rows (~115 MB)**, generated on first run rather
than committed. That size is the point: partitioning, columnar formats and
distributed transformation are decisions you can *measure* here rather than take
on faith. Lab 2 turns 116 MB of CSV into 25 MB of Parquet, and you watch it happen.

It also arrives with the defects an operational system really produces, in
known quantities recorded in `_data/manifest.json`:

| Defect | Looks like | First surfaces in |
|---|---|---|
| Duplicate ids | a retried export re-sent rows verbatim | Lab 2, enforced in Lab 8 |
| Null zone | the location lookup failed | Lab 2 |
| Unparseable timestamp | a timezone conversion emitted a string | Lab 2 |
| Negative amount | refunds recorded as negatives | Lab 5 |
| Late-arriving category | a new service area opens mid-quarter | Lab 9 |

Acceptance tests assert against the manifest, never against hardcoded numbers —
which is what lets the same suite be correct for four datasets of different
shapes and any `LAB_DATA_ROWS`.

## One-time setup

1. **Install Docker** and make sure it is running.
2. **Start the emulator:**
   ```bash
   ./labs/_harness/ministack.sh up
   ./labs/_harness/ministack.sh status     # should report "labs need: all present"
   ```
3. **Install the Python dependencies:**
   ```bash
   python3 -m venv .venv && source .venv/bin/activate
   pip install -r labs/requirements.txt
   ```
4. **Set your identifier and your dataset:**
   ```bash
   export LAB_STUDENT_ID=<your-ninernet-id>
   export LAB_DATASET=<mobility|energy|logistics|health>
   ```
   Lab 1 generates the extract on first run (~15 s) and writes the manifest the
   rest of the suite asserts against.

There is no step 5. You do not configure credentials, and nothing expires.

> **Disk space.** The emulator image is ~360 MB. Lab 5 additionally pulls the
> official AWS Glue Spark image (`amazon/aws-glue-libs`, **~5.5 GB**) the first
> time it runs a job. Pull it before class if you are on slow internet:
> `docker pull amazon/aws-glue-libs:glue_libs_4.0.0_image_01`

## Running a lab's self-check

```bash
cd labs/lab01-setup-s3
./test.sh          # RED before you build; GREEN when the lab is complete
```

Exit code `0` = all acceptance checks pass. `PROBE` lines are informational.

The labs are **cumulative** — Lab 2 queries what Lab 1 landed, Lab 8 models what
Lab 2 converted. Run them in order.

## Your work persists — and the commands that throw it away

Everything you build lives in a named Docker volume (`dsba6190-ministack-data`),
not inside the container, so it survives stopping the emulator, restarting
Docker, and rebooting.

```bash
./labs/_harness/ministack.sh down      # stop; your work is kept
./labs/_harness/ministack.sh up        # bring it back, exactly as you left it
```

Two commands **do** throw it away, and neither is reversible:

| Command | Effect |
|---|---|
| `ministack.sh reset` | Wipes every service back to empty. Keeps the container. |
| `ministack.sh destroy` | Removes the container **and** deletes the data volume. Asks you to type `DESTROY`. |

> **Stop it gracefully.** Service state — the Glue catalogue, KMS keys, secrets,
> streams, alarms — is written to disk when the emulator shuts down, so
> `ministack.sh down` (or `docker stop`) saves it. A `docker kill`, a force-quit
> of Docker Desktop, or a machine crash loses whatever changed since it started.
> S3 objects are written as they arrive and are not affected.

> **One exception: CloudFormation stacks do not persist.** Every other service the
> labs use survives a restart — the Glue catalogue, KMS keys, secrets, streams,
> state machines, alarms, and of course S3. CloudFormation is the one that comes
> back empty. Re-running your Lab 7 deploy restores it in about a second, and
> since the template is idempotent that is exactly what infrastructure-as-code is
> for. Do it before running `capstone/check.sh` if you have restarted since Week 7.


## Lab roster & verification status

All 14 weekly labs are verified **red→green**: the 12 CLI labs against a live
MiniStack, and the two AI labs via their Python `check.py`.

| Lab | Week / Topic | Type | Status |
|-----|--------------|------|--------|
| 01 | Env + S3 data lake (hardening, zones, versioning) | CLI | ✅ GREEN 17/17 |
| 02 | Formats + Athena (defect discovery, partitioning, serving) | CLI | ✅ GREEN 15/15 |
| 03 | Batch ingestion (Lambda + manifest + config) | CLI | ✅ GREEN 7/7 |
| 04 | Streaming (Kinesis, retention, tags, replay) | CLI | ✅ GREEN 7/7 |
| 05 | Transform (Glue Spark, cleansing, two aggregates) | CLI | ✅ GREEN 8/8 |
| 06 | Orchestration (Step Functions Choice + Retry) | CLI | ✅ GREEN 7/7 |
| 07 | IaC (CloudFormation, resources + outputs) | CLI | ✅ GREEN 5/5 |
| 08 | Dimensional modeling (grain, dedup, two dims, star) | CLI | ✅ GREEN 8/8 |
| 09 | Catalog + lifecycle (schema inference + IA transition) | CLI | ✅ GREEN 7/7 |
| 10 | Vectors (embeddings + FAISS index + semantic query) | Notebook | ✅ GREEN 5/5 |
| 11 | RAG (grounded answers + refusal threshold) | Notebook | ✅ GREEN 7/7 |
| 12 | Serving (serving tables + ranking + profile) | CLI | ✅ GREEN 8/8 |
| 13 | Monitoring (logs + alarm that fires + dashboard) | CLI | ✅ GREEN 6/6 |
| 14 | Security (KMS + rotation + Secrets Manager) | CLI | ✅ GREEN 8/8 |

**Total: 115/115 acceptance checks green** — 103 across the 12 CLI labs on a
clean emulator run in order, plus 12 in the two AI labs. The CLI suite is
verified against **two different dataset schemas** (`mobility` and `health`).

**Capstone:** `capstone/check.sh` verifies the whole pipeline end-to-end —
**17/17 GREEN**.

*(Weeks 15–16 are the capstone, not labs. Labs 10–11 run `python check.py` instead of `./test.sh`.)*

## How long each lab takes

Two different clocks. **Machine time** is measured — the reference solution plus
the self-check, wall-clock, on a warm emulator. **Estimated time** is the
student-facing figure: reading, adapting the commands to your own schema, the
`Your call` decision, the reflection, and one wrong turn.

| Lab | Machine | Estimated | Notes |
|---|---|---|---|
| 01 Data lake | 12 s | 60–90 min | +15 s the first time, generating the extract |
| 02 Formats + Athena | 23 s | 60–90 min | two full-dataset conversions |
| 03 Batch ingestion | 61 s | 50–70 min | Lambda runs in a real container |
| 04 Streaming | 6 s | 45–65 min | |
| 05 Glue Spark | 45 s | 55–80 min | **first run only:** ~5.5 GB image pull |
| 06 Orchestration | 8 s | 45–65 min | |
| 07 IaC | 3 s | 40–60 min | shortest lab |
| 08 Dimensional modeling | 28 s | 50–70 min | |
| 09 Catalog + lifecycle | 16 s | 45–70 min | |
| 10 Vectors | 14 s | 40–60 min | **first run only:** ~90 MB model download |
| 11 RAG | 7 s | 40–60 min | needs your own LLM key for the last step |
| 12 Serving | 11 s | 50–70 min | |
| 13 Monitoring | 6 s | 45–65 min | |
| 14 Security | 8 s | 55–80 min | |

**Whole suite: about 3½ minutes of machine time; roughly 14 hours of student
work across the semester** — a little under one hour per week, which is what a
3-credit course's lab component should cost.

Machine time is small enough that it is never the bottleneck, with two
exceptions, both **one-time** and both worth doing before class rather than
during it:

```bash
docker pull amazon/aws-glue-libs:glue_libs_4.0.0_image_01   # ~5.5 GB, for Lab 5
pip install -r labs/requirements.txt                        # ~1 GB (PyTorch), for Labs 10–11
```

The first `sentence-transformers` import also takes about a minute and downloads
a ~90 MB model before printing anything. That is not a hang.

## Working with the catalog

Athena's `CREATE DATABASE` and `CREATE EXTERNAL TABLE` are thin front-ends over
the Glue Data Catalog, and the labs call Glue directly instead:

```bash
glue_database "$DB"
glue_register_table "$DB" events_raw "s3://${LAB_BUCKET}/raw/events/" csv \
  "record_id:bigint,amount:double,category:string"
```

Registering a table is a **catalog** operation: it records where files live and
how to read them. Nothing is copied.

Two things produce data, and the labs keep them separate because they are
genuinely different jobs:

**`bulk_convert`** rewrites a whole dataset — a format conversion. Nothing is
aggregated, so pulling every row back through a query API would be the wrong
shape and needlessly slow (2 s here versus 74 s):

```bash
bulk_convert "$DB" events_parquet \
  "s3://${LAB_BUCKET}/raw/events/" "s3://${LAB_BUCKET}/curated/events_parquet/" \
  "${LAB_COL_CATEGORY}"        # optional partition column
```

**`athena_ctas`** runs SQL and persists a result that *reduces* — dimensions,
aggregates, serving tables. It is the job Athena's `CREATE TABLE AS SELECT` does:

```bash
athena_ctas "$DB" fact_events "s3://${LAB_BUCKET}/curated/fact_events/" \
  "SELECT t.record_id, z.zone_id, t.amount, t.category
     FROM events_raw t JOIN dim_zone z ON t.zone = z.zone" \
  category
```

It runs the query, writes the result to S3 as Parquet, and registers the table —
the same three steps CTAS performs, kept visible instead of collapsed into one
statement.

## Emulator behaviors worth knowing

These are real constraints the labs are built around. Two of them mirror genuine
AWS behavior; two are emulator limits.

| Behavior | Why it matters | How the labs handle it |
|---|---|---|
| **Deletes in a versioned bucket are logical** (real AWS behavior) | The data-lake bucket has versioning on from Lab 1. `aws s3 rm` writes a delete marker and keeps the bytes, so re-running a job leaves the previous output behind and a query over that prefix double-counts. | `s3_purge_prefix` removes every version. Labs call it before writing output. |
| **Spark leaves its `_temporary/` staging copy** (real S3 commit problem) | A "rename" on object storage is a copy, so the staged Parquet survives alongside the final file — one job run, two identical files, doubled row counts. | Lab 5 purges `_temporary/` after the run. |
| **Athena cannot write through the S3 API** (emulator limit) | The query engine reads and writes the emulator's filesystem directly, so files it writes never appear in `aws s3 ls`. | Labs never use Athena to produce data. `athena_ctas` reads results back through the API and writes them with `boto3`. |
| **SSE-KMS headers are accepted but not replayed** (emulator limit) | `head-object` will not report `ServerSideEncryption`, so an assertion on it can never pass. | Lab 14 teaches **client-side** encryption with `kms encrypt` plus the envelope pattern via `generate-data-key` — a stronger lesson, and verifiable. |

Two more worth noting: the AWS CLI attaches a `CRC64NVME` checksum to uploads
that the emulator rejects (`env.sh` sets `AWS_REQUEST_CHECKSUM_CALCULATION=when_required`),
and some Glue actions exist only in their `get-*` form (`get-jobs`, `get-crawlers`)
rather than `list-*`.

## Services used, and what backs them

Everything below is exercised by an acceptance test.

| Service | Lab(s) | What actually runs |
|---|---|---|
| S3 | all | Emulated object store, versioning + lifecycle + tagging |
| Athena | 2, 5, 8, 12 | **Real SQL** — a DuckDB engine over the catalogued S3 files |
| Glue Data Catalog | 2, 5, 8, 9, 12 | Databases, tables, partitions |
| Glue Spark jobs | 5 | **Real Spark** in the official `aws-glue-libs` container |
| Lambda | 3, 6 | **Real code execution** in Docker containers |
| Kinesis + Firehose | 4 | Streams, shards, iterators, retention, replay |
| Step Functions | 6 | **Real ASL interpreter** — Choice, Retry, Catch |
| CloudFormation | 7 | Stack engine with real resource provisioning |
| CloudWatch + Logs | 13 | Metrics, alarms, dashboards, log groups/streams |
| KMS | 14 | **Real cryptography** — encrypt/decrypt/data keys/rotation |
| Secrets Manager | 14 | Secret versions and staging labels |

### Recorded configuration, not local behaviour

These settings are stored and returned faithfully, but nothing local acts on them.
The tests say so in their wording rather than implying an effect that is not there:

| Setting | What does not happen locally |
|---|---|
| Glue worker count | The job runs in one container regardless; DPU cost and parallelism are conceptual |
| Glue crawler runs | Reports success but infers nothing — hence `infer_schema.py` |
| S3 Lifecycle | The rule is stored; nothing ever tiers or expires |
| KMS key rotation | The flag is set; material is never rotated |
| Kinesis retention | The window is recorded; records are not expired |

Everything else the labs assert is observable behaviour — Spark writes real Parquet,
Lambda executes your code under a real memory limit, SQL returns wrong answers for
wrong queries, CloudFormation creates resources visible to their own services, and
CloudWatch alarms genuinely evaluate your metric rather than merely storing a threshold.

### Not available locally

`DataBrew`, `QuickSight`, `Redshift`, `Lake Formation`, and `Macie` are not
emulated. Lab 12 previously registered a DataBrew dataset; it now computes an
equivalent **data profile in SQL** (row counts, null counts, distinct counts,
ranges), which is what a DataBrew profile job produces and is reproducible and
diffable between runs. Redshift MPP architecture, fine-grained Lake Formation
permissions, and BI dashboards remain **conceptual/demo** content — the same
position they held under the previous AWS Academy setup, for different reasons.

### Glue crawlers

The emulator implements the crawler *API* (create, start, state, last-crawl
status) but does not perform schema inference — no emulator does. Lab 9
therefore configures a real crawler **and** implements the inference step
explicitly in `infer_schema.py`: list the prefix, sample the files, widen a type
per column, write the table definition. This makes visible the two things a
managed crawler hides — that inference is a *heuristic over a sample*, and that
the result is only metadata.
