# Lab 8 — Dimensional Modeling on the Lakehouse

**Course:** DSBA 6910 · **Week 8 (Domain 2)** · **CLO 4** · **DEA-C01:** D2 (2.4.1, 2.4.5)
**Estimated time:** 50–70 min · **Cost:** $0 locally (on AWS: Athena bytes scanned)
**Prerequisite:** Lab 2 complete (`events_raw` table in your Glue database).

> **Why not Amazon Redshift?** Redshift is not part of the local environment, so this lab teaches the *modeling* skills — star schemas, surrogate keys, partitioned fact tables — on **Athena + the Glue Data Catalog**, where every query genuinely executes. Redshift's MPP architecture, distribution keys, and sort keys are covered in lecture. The model you build here maps directly onto a Redshift schema: the difference is where the compute lives, not how the data is shaped.

## The situation — Three analysts, three different numbers

Three people wrote their own version of the same revenue-by-zone query and got three answers. Two of them join on a text field that has trailing spaces in some rows; one of them double-counts because the extract re-sends rows. The analytics lead wants one modelled source of truth.

**Done when:** a fact table with an enforced grain and conformed dimensions exists, a star join reproduces the revenue number, and duplicate source rows cannot inflate a total.

## Learning objectives

1. Design a **star schema**: a fact table surrounded by dimension tables.
2. Generate **surrogate keys** for a dimension.
3. Build a **partitioned** fact table and explain how partitioning prunes scans (the lake analogue of a Redshift sort key).
4. Query the model with **fact × dimension joins**.

Produces **Pipeline Milestone M6** — a modeled analytics layer.

## Background — dimensional (Kimball) modeling

Analytics warehouses favor a **star schema**: a central **fact** table (one row per event — here, a trip) holding measures (fare, distance) and **foreign keys** to **dimension** tables (descriptive context — here, the pickup zone). Dimensions get compact **surrogate keys** (integers) instead of repeating text everywhere. Partitioning the fact table by a low-cardinality column (e.g., `category`) lets the engine skip irrelevant data — the same idea as a Redshift sort key or a Snowflake micro-partition.

## Steps

```bash
source labs/_harness/env.sh
DB="dsba6910_${LAB_STUDENT_ID}"
```

**1. Build the zone dimension** with a surrogate key:
```bash
athena_ctas "$DB" dim_zone "s3://${LAB_BUCKET}/curated/dim_zone/" \
  "SELECT CAST(row_number() OVER (ORDER BY zone) AS bigint) AS zone_id,
          zone
     FROM (SELECT DISTINCT zone FROM events_raw)"
```
> `zone_id` is a **surrogate** key: it is generated here, by the warehouse, and
> means nothing to the source system. That is the point — if the upstream system
> renames a zone or reuses an identifier, your fact table's foreign keys survive.

**2. Build the payment dimension:**
```bash
athena_ctas "$DB" dim_category "s3://${LAB_BUCKET}/curated/dim_category/" \
  "SELECT CAST(row_number() OVER (ORDER BY category) AS bigint) AS payment_id,
          category
     FROM (SELECT DISTINCT category FROM events_raw)"
```

**3. Build the partitioned fact table:**
```bash
athena_ctas "$DB" fact_events "s3://${LAB_BUCKET}/curated/fact_events/" \
  "SELECT t.record_id, z.zone_id, t.party_size, t.quantity,
          t.amount, t.category
     FROM events_raw t
     JOIN dim_zone z ON t.zone = z.zone" \
  category
```
The fact row carries `zone_id` — a number — instead of repeating the zone's name
on all 12 rows. At scale that is the difference between storing a short integer
and a long string a billion times.

**4. Query the star** (join fact back to the dimension):
```bash
athena_state "SELECT z.zone, COUNT(*) AS events, ROUND(SUM(f.amount),2) AS revenue
              FROM fact_events f JOIN dim_zone z ON f.zone_id = z.zone_id
              GROUP BY z.zone ORDER BY revenue DESC" "$DB"
```

**5. See the partitions** that were written:
```bash
aws s3 ls "s3://${LAB_BUCKET}/curated/fact_events/" --recursive
```
Note the `category=card/` and `category=cash/` folders — physical partitioning.

**6. Build the star summary** used by Lab 12:
```bash
athena_ctas "$DB" v_star_summary "s3://${LAB_BUCKET}/curated/v_star_summary/" \
  "SELECT z.zone, f.category, COUNT(*) AS events,
          ROUND(SUM(f.amount),2) AS revenue
     FROM fact_events f JOIN dim_zone z ON f.zone_id = z.zone_id
    GROUP BY z.zone, f.category"
```

## Your call

**Declare your fact table's grain in one sentence before you build it**, then decide which source columns are measures, which are foreign keys, and which are degenerate dimensions that belong on the fact itself. Your dataset's columns are not the same as your neighbour's.

Record your decision and reasoning in your capstone notes — the architecture-decision report is built from these.

## Self-check ✅

```bash
./test.sh
```
Expected: `8 passed, 0 failed` (dim_zone=11, dim_category=2, fact=12, partitioned output, 2-dimension star view).

## Cleanup & cost

Athena on this data is effectively free; keep the tables for later labs. **Stop** the emulator between sessions: `./labs/_harness/ministack.sh down`.

## Submit

Submit `./test.sh` output (**8 passed**) and your revenue-by-zone results from step 3.

> **Reflection (graded):** You partitioned by `category` (2 values). Name a column in this dataset that would be a **bad** partition choice and explain why (think cardinality and file count). Then state which column you'd choose to emulate a Redshift **sort key** for time-range queries.
