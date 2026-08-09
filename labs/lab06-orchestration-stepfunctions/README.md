# Lab 6 — Orchestration with AWS Step Functions

**Course:** DSBA 6910 · **Week 6 (Domain 1)** · **CLO 3** · **DEA-C01:** D1 (1.3.1–1.3.4), 1.1.5–1.1.6
**Estimated time:** 45–65 min · **Cost:** $0 locally (on AWS: per state transition)
**Prerequisite:** Lab 1 complete.

## The situation — It failed silently, twice

The nightly rebuild has two steps that must run in order. Last month one of them failed and the other ran anyway, publishing a half-built summary that nobody noticed for three days. Operations wants the sequence to be explicit, to retry a transient failure, and to stop rather than publish garbage.

**Done when:** the workflow branches on whether its input is healthy, retries a transient failure with backoff, and its run history shows what happened without anyone reading logs.

## Learning objectives

1. Explain orchestration vs scheduling, and why pipelines need a workflow engine.
2. Author a **Step Functions** state machine (Amazon States Language) that invokes a **Lambda** task.
3. Pass an **execution role** to both services — the AWS permission model in action.
4. Run, monitor, and reason about retries/fault tolerance.

> **Environment note (verified):** Step Functions runs a **real Amazon States Language interpreter** locally — `Choice` branches are evaluated, `Retry` and `Catch` policies fire, and `Task` states genuinely invoke your Lambda. Managed Airflow (MWAA) is not exercised in this course; Airflow/DAG concepts are covered in lecture, and the orchestration ideas you build here — branching on state, retrying with backoff, catching and routing failures — are the same ones a DAG expresses.

## Background — why orchestrate?

Individual tasks (ingest, transform, load) must run **in order, with retries, branching, and alerting**. An orchestrator coordinates them as a workflow (a DAG). **Step Functions** is a serverless state machine: you describe states in JSON (ASL), and AWS runs them, handling retries and passing data between steps. Each service the workflow calls is invoked using the state machine's **IAM role**, which is why the role is passed at creation time rather than at run time.

## The workflow

A one-task pipeline: a **`Validate`** state invokes a Lambda (`src/handler.py`) that counts objects in the raw zone and returns a status. It's deliberately small so you can focus on the orchestration mechanics; you'll extend it in the capstone to chain ingest → transform → notify.

## Steps

Set your environment (from Lab 1) and role ARN:
```bash
source labs/_harness/env.sh
export LAB_STUDENT_ID=<your-ninernet-id>
BUCKET="dsba6910-${LAB_STUDENT_ID}-datalake"
FN="dsba6910_${LAB_STUDENT_ID}_validate"
SM="dsba6910_${LAB_STUDENT_ID}_pipeline"
ROLE_ARN="arn:aws:iam::$(aws sts get-caller-identity --query Account --output text):role/LabRole"
```

**1. Package and deploy the Lambda**, passing its execution role:
```bash
zip -j function.zip src/handler.py
aws lambda create-function --function-name "$FN" --runtime python3.12 \
  --role "$ROLE_ARN" --handler handler.handler --timeout 30 \
  --zip-file fileb://function.zip
aws lambda wait function-active-v2 --function-name "$FN"
FN_ARN=$(aws lambda get-function --function-name "$FN" --query 'Configuration.FunctionArn' --output text)
```

**2. Define the state machine** — save this as `pipeline.asl.json` (substitute `$FN_ARN`):
```json
{
  "StartAt": "Validate",
  "States": {
    "Validate": {
      "Type": "Task",
      "Resource": "arn:aws:states:::lambda:invoke",
      "Parameters": { "FunctionName": "FN_ARN_HERE", "Payload": { "bucket.$": "$.bucket" } },
      "End": true
    }
  }
}
```

**3. Create it** with the same execution role and **run it**:
```bash
SM_ARN=$(aws stepfunctions create-state-machine --name "$SM" \
  --role-arn "$ROLE_ARN" --definition file://pipeline.asl.json --query stateMachineArn --output text)
EXEC=$(aws stepfunctions start-execution --state-machine-arn "$SM_ARN" \
  --input "{\"bucket\":\"$BUCKET\"}" --query executionArn --output text)
aws stepfunctions describe-execution --execution-arn "$EXEC" --query 'status'
```
Watch the visual graph and each state's input/output in the **Step Functions console**.

**4. Extend it (in your notes):** add a second state (e.g., an SNS notify on success) and a `Retry` block on the task. Sketch how you'd chain a Glue job (Lab 5) as a `.sync` task.

## Your call

**Set your own retry policy** — how many attempts, what backoff, and which errors are worth retrying at all. A transient throttle and a malformed input both fail; only one of them gets better if you try again.

Record your decision and reasoning in your capstone notes — the architecture-decision report is built from these.

## Self-check ✅

```bash
./test.sh
```
Expected: `7 passed, 0 failed` — Lambda + state machine exist, the workflow has a Choice health-gate and a Retry, and the latest execution SUCCEEDED with a healthy validation.

## Cleanup & cost

Lambda and Step Functions have **no idle cost** (you pay per invocation/transition), but tidy up when done:
```bash
aws stepfunctions delete-state-machine --state-machine-arn "$SM_ARN"
aws lambda delete-function --function-name "$FN"
```
**Stop** the emulator between sessions: `./labs/_harness/ministack.sh down`.

## Submit

Submit `./test.sh` output (**7 passed**) and a screenshot of the execution graph from the console.

> **Reflection (graded):** Our workflow has one step and no retries. Describe two failure modes a real ingest→transform→load pipeline faces, and the specific Step Functions feature (`Retry`, `Catch`, `Choice`, `.sync`, timeouts) you'd use for each.
