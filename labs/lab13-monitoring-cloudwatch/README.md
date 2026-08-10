# Lab 13 — Operations & Monitoring with CloudWatch

**Course:** DSBA 6910 · **Week 13 (Domain 3)** · **CLO 6** · **DEA-C01:** D3 (3.3.x), 3.1.9
**Estimated time:** 45–65 min · **Cost:** $0 locally (on AWS: ~$0.10/mo per alarm)
**Prerequisite:** Lab 1 complete.

## The situation — Three days of wrong numbers

The pipeline failed quietly and the first anyone knew was a board report built on stale data. The question in the retro was not 'why did it fail' but 'why did nobody find out'.

**Done when:** the pipeline emits a signal you can alarm on, an alarm fires on the condition that actually matters, and a dashboard answers 'did last night run?' at a glance.

## Learning objectives

1. Emit and store pipeline logs in **CloudWatch Logs**.
2. Publish a **custom metric** that represents pipeline health (rows processed).
3. Create a **CloudWatch alarm** that fires on a bad condition.
4. Explain observability: logs (what happened) vs metrics (how much) vs alarms (tell me).

## Background

A pipeline you can't see is a pipeline you can't operate. **CloudWatch** is the observability backbone: **Logs** capture events (Glue/Lambda/Step Functions write here automatically), **Metrics** are time-series numbers (built-in per service, plus your own **custom metrics**), and **Alarms** watch a metric and notify (often via SNS, Lab 6) when it crosses a threshold. Data engineers instrument the *data* too — e.g., row counts and null rates — not just the infrastructure.

## Steps

```bash
source labs/_harness/env.sh
export LAB_STUDENT_ID=<your-ninernet-id>
LG="/dsba6910/${LAB_STUDENT_ID}/pipeline"
ALARM="dsba6910-${LAB_STUDENT_ID}-rows-low"
```

**1. Create a log group** for your pipeline (and cap retention so logs don't accumulate cost):
```bash
aws logs create-log-group --log-group-name "$LG"
aws logs put-retention-policy --log-group-name "$LG" --retention-in-days 7
```

**2. Publish a custom health metric** (rows processed on the last run):
```bash
aws cloudwatch put-metric-data --namespace DSBA6910 \
  --metric-name PipelineRowsProcessed --value 12 \
  --dimensions Name=Student,Value="$LAB_STUDENT_ID"
```

**3. Alarm if the pipeline processes too little** (rows < 1 → something broke):
```bash
aws cloudwatch put-metric-alarm --alarm-name "$ALARM" \
  --namespace DSBA6910 --metric-name PipelineRowsProcessed \
  --dimensions Name=Student,Value="$LAB_STUDENT_ID" \
  --statistic Sum --period 300 --evaluation-periods 1 \
  --threshold 1 --comparison-operator LessThanThreshold \
  --treat-missing-data breaching
```

**4. Inspect** the alarm state and (in the console) the built-in Glue/Lambda logs from Labs 5–6:
```bash
aws cloudwatch describe-alarms --alarm-names "$ALARM" --query 'MetricAlarms[0].StateValue'
```

**5. (Connect it)** In your notes, wire this alarm to the SNS topic pattern from Lab 6 so a breach emails you — that's a complete detect-and-notify loop.

## Your call

**Set your alarm threshold from your own data, not from a round number.** Look at the row counts your pipeline has produced, decide what 'abnormal' means, and state the false-positive cost of getting it wrong.

Record your decision and reasoning in your capstone notes — the architecture-decision report is built from these.

## Self-check ✅

```bash
./test.sh
```
Expected: `6 passed, 0 failed` (log group + log stream event + alarm + dashboard).

## Cleanup & cost

```bash
aws cloudwatch delete-alarms --alarm-names "$ALARM"
aws logs delete-log-group --log-group-name "$LG"
```
**Stop** the emulator between sessions: `./labs/_harness/ministack.sh down`.

## Submit

Submit `./test.sh` output (**6 passed**) and the alarm's `StateValue`.

> **Reflection (graded):** Row count is one data-quality signal. Name two more pipeline metrics you'd alarm on, and for each state the threshold logic (e.g., "> N" vs "< N") and why.
