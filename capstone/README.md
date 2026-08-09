# DSBA 6910 — Individual Capstone Project

**Weeks 15–16 · 35% of the course grade** (30% project + 5% presentation) · **CLO 8, CLO 9**

## The engagement

You are the data engineer for one of four Charlotte businesses. Each has the same
problem in a different shape: an operational system produces a large daily
extract, nobody trusts the numbers coming out of it, and the analytics team is
maintaining spreadsheets because the platform does not exist yet.

Your capstone is the platform: a **complete, individual, end-to-end cloud data
pipeline**. It is not a cold-start project — you have been building it **all
semester** as the cumulative pipeline (Milestones M0–M12) behind each weekly lab.
Weeks 15–16 are for **integrating, optimizing, documenting, and defending** it.

Two things make this a real engagement rather than a checklist:

- **Your source is not clean.** The extract carries duplicate ids from retried
  exports, null zones, unparseable timestamps, negative amounts, and a category
  that only appears in the final month. Every one of those is in your data right
  now. A pipeline that produces confident wrong numbers fails this capstone.
- **Your source is not small.** At roughly a million rows, the design decisions
  the labs argued for — columnar formats, partitioning, distributed
  transformation — are decisions you can actually measure rather than assert.

The deliverable answers one question a hiring manager would ask: *"Can you
design, build, operate, secure, and justify a cloud data pipeline end to end?"*

## The pipeline you must deliver

Your pipeline must ingest a dataset, refine it through a lakehouse, serve it for analytics, add a modern AI capability, and be secured and observable — with your architecture and cost/performance choices justified in writing.

**Required capabilities** (each maps to milestones and the DEA-C01 domains):

| # | Capability | Evidence | Labs it builds on |
|---|-----------|----------|-------------------|
| 1 | **Ingestion — batch** | Data lands in `raw/` via Glue/Lambda | 3 |
| 2 | **Ingestion — streaming** | A Kinesis path (or documented design) | 4 |
| 3 | **Lakehouse storage** | `raw/` + `curated/` zones; Parquet; partitioning | 1, 2 |
| 4 | **Distributed transformation** | A Glue Spark job producing curated data | 5 |
| 5 | **Orchestration** | A Step Functions workflow tying steps together | 6 |
| 6 | **IaC** | At least one component deployed via CloudFormation | 7 |
| 7 | **Data modeling** | A star schema (fact + dimension) in the catalog | 8 |
| 8 | **Cataloging + lifecycle** | Glue crawler/catalog + an S3 Lifecycle rule | 9 |
| 9 | **AI capability** | A vector store + a grounded RAG query (BYO-key) | 10, 11 |
| 10 | **Serving** | An Athena serving view / dashboard-ready layer | 12 |
| 11 | **Monitoring** | A CloudWatch alarm + logs on the pipeline | 13 |
| 12 | **Security** | KMS encryption + a Secrets Manager secret | 14 |
| 13 | **Cost/performance optimization** | ≥1 measured, justified optimization | 15 |

> You may exceed these (e.g., data-quality gates, EventBridge scheduling, SNS alerting).
> Services not emulated locally — Redshift, QuickSight, Lake Formation, DataBrew — are
> **not** required and you are not penalized for their absence; use the course's
> substitutes (Athena/Glue modeling, SQL profiling, notebook visualisation) exactly as
> the labs do. Argue for the managed service in your report where it would be the right
> production choice.

> **Data quality is graded, not optional.** Capability 7 (modeling) is only
> complete if your fact table honours its grain — `check.sh` asserts there are no
> duplicate ids in `fact_events`, and that its row count matches the clean-row
> count in your manifest. Decide deliberately whether each defect class is
> dropped, corrected, or quarantined, and defend that choice in your report.

## Your dataset

You chose one of four source systems in **Week 1** and have carried it through
every lab. Each has its **own schema** — different column names, different column
counts, different units — so no two students' pipelines are the same and no
classmate's SQL will run unchanged against yours.

| Choice | Client | One row is | Physical measure |
|---|---|---|---|
| `mobility` | Queen City Mobility | a rideshare trip | miles |
| `energy` | Carolina Charge Network | a charging session | kWh |
| `logistics` | Piedmont Parcel | a parcel delivery | kilograms |
| `health` | Mecklenburg Community Clinics | a clinic visit | minutes |

Regenerate or inspect yours at any time:

```bash
python3 labs/_data/generate.py --list                 # the four options
python3 labs/_data/generate.py --dataset <choice>     # regenerate your extract
```

What the four share is a set of **roles**: every feed identifies its events,
stamps start and end, measures something physical, charges money, classifies the
event, locates it, and carries operator free text. Recognising those roles in an
unfamiliar schema is the transferable skill — it is exactly what a platform team
does when onboarding a new source. The harness publishes your mapping as
`LAB_COL_ID`, `LAB_COL_ZONE`, `LAB_COL_AMOUNT` and so on, and the free-text
column is what feeds the vector/RAG capability.

**Switching datasets** for the capstone is allowed with instructor approval by
the start of Week 15, but you will be re-running every milestone against the new
schema — budget for it.

## Deliverables (submit all four)

1. **Working pipeline** on the local emulator, reproducible from your repo
   (scripts/IaC + a README that rebuilds it from an empty emulator). "It works on
   my machine" is disqualifying: the grader runs `ministack.sh reset` first.
2. **Architecture-Decision Report** — use `architecture-decision-report-template.md`. Justify every major service choice and the trade-offs (cost, performance, scalability, reliability, security), referencing the AWS **Well-Architected Analytics Lens**.
3. **Cost & Performance Analysis** — use `cost-performance-analysis-template.md`.
   Include at least **one measured optimization**, with real before/after numbers
   from your own pipeline. At a million rows these are measurements, not
   estimates: CSV vs Parquet bytes, a partitioned scan vs a full one, one worker
   vs two, `bulk_convert` vs pulling rows through the query API. State what you
   measured, how, and what it would mean on real AWS pricing.
4. **Presentation + live defense** (Week 16) — see `presentation-guide.md`.

## Milestone timeline (already underway)

| Milestone | By end of | Produced in |
|---|---|---|
| M0 — data lake + formats + first data-quality read | Week 2 | Labs 1–2 |
| M1–M5 — ingest → transform → orchestrate → IaC | Week 7 | Labs 3–7 |
| M6–M7 — modeling (grain enforced) + catalog/lifecycle | Week 9 | Labs 8–9 |
| M8–M9 — vectors + RAG | Week 11 | Labs 10–11 |
| M10–M12 — serve + monitor + secure | Week 14 | Labs 12–14 |
| **Capstone integration + optimization** | **Week 15** | Build studio |
| **Presentation + defense** | **Week 16** | — |

## Week 15 — Build Studio

A short cost/performance-optimization clinic, then a **supervised individual build studio**: integrate your milestones into one coherent pipeline, run the **capstone acceptance check** (below), and complete your optimization. Instructor consults 1:1.

## Week 16 — Presentation & Certification Readiness

Individual **demo + architecture defense** (see the presentation guide), the **full-length DEA-C01 readiness practice exam**, a domain-by-domain review, and exam logistics.

## Self-check — the capstone acceptance test

Consistent with every lab this term, your capstone ships with an automated check:

```bash
export LAB_STUDENT_ID=<your-id>
export LAB_DATASET=<your Week 1 choice>
cd capstone
./check.sh
```

It verifies the required capabilities exist (S3 zones, catalog + star schema,
transformation output, orchestration, serving layer, monitoring, security, IaC,
vector artifacts) **and that your data is sound** — that the raw zone holds a real
dataset, that `fact_events` matches the clean-row count in your manifest, and that
it carries no duplicate ids. **A green check is necessary but not sufficient** —
the report and defense carry the judgment. Run it before you submit and screenshot
the result.

## Submission checklist

- [ ] `./check.sh` passes (screenshot included)
- [ ] Repo rebuilds the pipeline (scripts/IaC + rebuild README)
- [ ] Architecture-Decision Report (from template)
- [ ] Cost & Performance Analysis with ≥1 measured optimization
- [ ] AI-use documentation (per syllabus §14)
- [ ] Presentation slides + demo ready
- [ ] Pipeline rebuilds from empty: `ministack.sh reset` then your rebuild script

## Grading

See `RUBRIC.md` (100 pts → 30% project) + presentation rubric (→ 5%). The five criteria — correctness, architecture/service selection, cost/performance, security/governance, communication — are the same ones your weekly labs used, now applied to the whole system.

## Academic integrity & AI use

Per syllabus §14: the pipeline, report, and defense must be **your own work and understanding**. You may (and in the AI unit, must) use AI tools as coding/learning aids **with documentation**; you may **not** present AI-generated architecture or analysis you can't explain and defend. The Week-16 defense exists partly to confirm authorship.
