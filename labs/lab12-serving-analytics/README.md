# Lab 12 — Serving & Analyzing Data

**Course:** DSBA 6910 · **Week 12 (Domain 3)** · **CLO 6** · **DEA-C01:** D3 (3.2.x, 3.1.6, 3.1.7)
**Estimated time:** 50–70 min · **Cost:** $0 locally (on AWS: Athena bytes scanned)
**Prerequisite:** Lab 8 complete (star schema `fact_events` + `dim_zone`).

## The situation — Publishing something people will trust

The BI team is ready to build dashboards but will not point them at tables that change shape without warning. Before you hand anything over, you need to know — and be able to show — that the numbers are sound.

**Done when:** a stable serving layer exists, expensive ranking is computed once rather than per dashboard refresh, and a profile of the published data is reproducible between runs.

## Learning objectives

1. Serve data to consumers with reusable **Athena views** (a semantic layer).
2. Compute analytics — aggregation, grouping, and derived measures.
3. Register a **Glue DataBrew** dataset for no-code profiling.
4. Reason about serverless serving vs a provisioned BI warehouse.

> **Environment note (verified):** **DataBrew and QuickSight are not part of the local environment.** BI dashboards are shown via instructor demo. Rather than clicking through DataBrew's profiling UI, you express the same profile — row counts, null counts, distinct counts, ranges — **as SQL**, which has two advantages worth internalizing: the profile is reproducible, and it can be diffed between runs to catch data drift. You build the query/serving layer that any downstream tool (QuickSight, a notebook, a BI tool) would sit on top of.

## Background

The final stage of the lifecycle is **serving** — making trustworthy data available to analysts, dashboards, and ML. A **view** is a saved query that gives consumers a clean, stable interface without exposing raw table complexity (a lightweight **semantic layer**). **DataBrew** is a visual profiling/prep tool for quickly understanding data quality before you serve it.

## Steps

```bash
source labs/_harness/env.sh
DB="dsba6910_${LAB_STUDENT_ID}"
```

**1. Build a serving table** over the star schema:
```bash
athena_ctas "$DB" v_zone_summary "s3://${LAB_BUCKET}/curated/v_zone_summary/" \
  "SELECT z.zone,
          COUNT(*)                       AS events,
          ROUND(SUM(f.amount), 2)   AS revenue,
          ROUND(AVG(f.quantity), 2) AS avg_quantity
     FROM fact_events f JOIN dim_zone z ON f.zone_id = z.zone_id
    GROUP BY z.zone"
```

**2. Query it** like any table — consumers never see the join:
```bash
athena_state "SELECT * FROM v_zone_summary ORDER BY revenue DESC" "$DB"
```
This is the actual job of a serving layer: the dashboard author does not need to
know your star schema, your surrogate keys, or which table is the fact.

**3. Add a ranking measure** with a window function:
```bash
athena_ctas "$DB" v_zone_rank "s3://${LAB_BUCKET}/curated/v_zone_rank/" \
  "SELECT zone, revenue,
          RANK() OVER (ORDER BY revenue DESC) AS revenue_rank
     FROM v_zone_summary"
```
Try the share-of-total variant too:
```bash
athena_state "SELECT zone, revenue,
                     ROUND(100.0 * revenue / SUM(revenue) OVER (), 1) AS pct_of_total
              FROM v_zone_summary ORDER BY pct_of_total DESC" "$DB"
```

**4. Profile the dataset before you publish it.**

Never hand a table to a dashboard without knowing its shape. A profile answers
*can this be trusted downstream?* — how many rows, how many nulls, how many
distinct values, what range:
```bash
athena_ctas "$DB" v_zone_profile "s3://${LAB_BUCKET}/curated/v_zone_profile/" \
  "SELECT COUNT(*)                                             AS row_count,
          COUNT(DISTINCT zone)                          AS distinct_zones,
          SUM(CASE WHEN zone IS NULL THEN 1 ELSE 0 END) AS null_zones,
          SUM(CASE WHEN revenue     IS NULL THEN 1 ELSE 0 END) AS null_revenue,
          ROUND(MIN(revenue), 2)                               AS min_revenue,
          ROUND(MAX(revenue), 2)                               AS max_revenue,
          ROUND(AVG(revenue), 2)                               AS avg_revenue
     FROM v_zone_summary"

athena_state "SELECT * FROM v_zone_profile" "$DB"
```
> AWS Glue DataBrew produces exactly these numbers from a point-and-click UI.
> Writing them as SQL costs a few more minutes and buys two things the UI cannot:
> the profile is **reproducible**, and it can be **diffed between runs** — which
> is how you detect that an upstream change quietly started sending nulls.

**5. (Demo)** Your instructor will connect a BI dashboard to `v_zone_summary` —
that's the layer that sits on the serving tables you just built.

## Your call

**Choose the metrics in your profile.** Row count and nulls are table stakes; pick two more that would actually catch the failure modes *your* dataset is prone to, and say which failure each one catches.

Record your decision and reasoning in your capstone notes — the architecture-decision report is built from these.

## Self-check ✅

```bash
./test.sh
```
Expected: `8 passed, 0 failed` (summary view + window-function ranking view + DataBrew dataset).

## Cleanup & cost

Views and DataBrew datasets are free; tidy up when done:
```bash
aws databrew delete-dataset --name "$DS"
```
**Stop** the emulator between sessions: `./labs/_harness/ministack.sh down`.

## Submit

Submit `./test.sh` output (**8 passed**) and your `pct_of_total` results from step 3.

> **Reflection (graded):** Views recompute on every query. When would you instead **materialize** this summary (a physical table refreshed on a schedule), and what do you trade away by doing so?
