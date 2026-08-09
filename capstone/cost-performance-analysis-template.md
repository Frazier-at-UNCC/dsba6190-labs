# Cost & Performance Analysis — <Your Name>

## 1. The measured optimization (required)

Pick one real optimization in your pipeline and **measure** it. State the hypothesis, the method, and before/after numbers.

| | Before | After | Change |
|---|---|---|---|
| Metric (e.g., Athena **data scanned**, Glue **runtime**, DPU-min, $ est.) | | | |
| Command / query used to measure | | | |

**Example patterns you can use:**
- Athena **bytes scanned**: same query on raw CSV vs Parquet vs partitioned Parquet (Lab 2). Report the three "Data scanned" values.
- **Partition pruning**: `WHERE category='card'` on `events_partitioned` vs an unpartitioned table.
- **Glue** worker count or job runtime tuning (Lab 5).

**Interpretation:** why did it change, and what's the \$ implication at 1000× the data?

## 2. Cost inventory

| Component | Pricing model | Idle cost? | Your teardown step |
|---|---|---|---|
| S3 (storage + requests) | per GB / per 1k req | tiny | lifecycle rule |
| Athena | per TB scanned | none | — |
| Glue jobs | per DPU-hour | none | delete job |
| Kinesis | per shard-hour | **yes** | delete stream |
| KMS / Secrets | per key/secret-month | **yes** | schedule deletion / delete |
| Lambda / Step Functions | per invocation | none | delete |

Note which of your resources **bill while idle** and confirm your teardown covers them.

## 3. Performance discussion

- Where is the current bottleneck, and how would you know (which metric)?
- What's the first thing that breaks as data volume/velocity grows 100×, and your fix?

## 4. Evidence
Paste the console output / screenshots that back up your before/after numbers.
