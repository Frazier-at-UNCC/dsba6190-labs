# Lab 7 — Infrastructure as Code with CloudFormation

**Course:** DSBA 6910 · **Week 7 (Domain 1)** · **CLO 3** · **DEA-C01:** D1 (1.4.5, 1.4.8, 1.4.9)
**Estimated time:** 40–60 min · **Cost:** $0 locally (on AWS: the resources the stack creates)
**Prerequisite:** Lab 1 complete. **Midterm week.**

## The situation — The person who built it left

Your predecessor created the pipeline's supporting resources by hand. There is no record of what exists, no way to stand up an identical environment for testing, and no way to tear one down cleanly. You have been asked to make the environment reproducible before anything else is added to it.

**Done when:** the resources are described in a template under version control, deploying it twice changes nothing the second time, and one command removes everything it created.

## Learning objectives

1. Explain why data platforms are provisioned as **code**, not clicks (reproducibility, review, versioning).
2. Author a **CloudFormation** template describing pipeline resources.
3. **Deploy** and **update** a stack idempotently, and read its outputs.
4. Connect IaC to software-engineering practice (Git, review, CI/CD).

## Background

Clicking resources into existence in the console isn't reproducible, reviewable, or recoverable. **Infrastructure as Code (IaC)** captures your environment as a declarative template you commit to Git. **CloudFormation** (and CDK/SAM, which generate CloudFormation) take a template and converge your account to that desired state — creating, updating, or deleting resources as a single **stack**. This is how a whole pipeline environment becomes one reviewed, versioned artifact.

## Steps

```bash
source labs/_harness/env.sh
export LAB_STUDENT_ID=<your-ninernet-id>
STACK="dsba6910-${LAB_STUDENT_ID}-pipeline"
```

**1. Read** `cloudformation/pipeline.yaml` — it declares an SNS alert topic and a CloudWatch log group, parameterized by `StudentId`.

**2. Deploy the stack** (idempotent — creates on first run, updates after):
```bash
aws cloudformation deploy --stack-name "$STACK" \
  --template-file cloudformation/pipeline.yaml \
  --parameter-overrides "StudentId=$LAB_STUDENT_ID"
```

**3. Inspect status and outputs:**
```bash
aws cloudformation describe-stacks --stack-name "$STACK" \
  --query 'Stacks[0].{Status:StackStatus,Outputs:Outputs}'
```

**4. Change the code, re-deploy** — e.g., edit `RetentionInDays: 7` → `14` in the template and run the deploy command again. Notice CloudFormation makes only the necessary change (a **change set**), not a rebuild. This is the value of declarative IaC.

**5. (Connect it)** Put this template under Git with your lab code. In your notes, describe the CI/CD flow: commit → PR review → automated `cloudformation deploy` on merge.

## Your call

Not everything belongs in a template. **Decide what you would deliberately leave out of IaC** for this pipeline and why — think about what has a lifecycle different from the stack's.

Record your decision and reasoning in your capstone notes — the architecture-decision report is built from these.

## Self-check ✅

```bash
./test.sh
```
Expected: `5 passed, 0 failed` (stack COMPLETE, >=2 resources, TopicArn output, log group present).

## Cleanup & cost

Delete the whole environment in one command (that's the other half of IaC):
```bash
aws cloudformation delete-stack --stack-name "$STACK"
```
**Stop** the emulator between sessions: `./labs/_harness/ministack.sh down`.

## Submit

Submit `./test.sh` output (**5 passed**) and your stack's Outputs. In your write-up, explain what changed between your first deploy and your retention-days re-deploy.

> **Reflection (graded):** You deleted the stack with one command and every resource went with it. Describe a scenario where that single-command teardown prevents a real problem that hand-created ("clickops") resources would cause.
