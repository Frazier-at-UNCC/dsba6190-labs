#!/usr/bin/env bash
# Lab 6 acceptance test — Orchestration with AWS Step Functions + Lambda.
#
# Run:  LAB_STUDENT_ID=<your-id> ./test.sh

# shellcheck disable=SC1091
source "$(dirname "$0")/../_harness/env.sh"

SM="dsba6910_${LAB_STUDENT_ID}_pipeline"
FN="dsba6910_${LAB_STUDENT_ID}_validate"

echo "== Lab 6 · Preflight =="
assert_success "raw extract present (Lab 1)" \
  aws s3api head-object --bucket "$LAB_BUCKET" --key "$LAB_RAW_KEY"

echo
echo "== Lab 6 · Capability probes =="
probe "Step Functions: list state machines" aws stepfunctions list-state-machines
probe "Lambda: list functions"              aws lambda list-functions

echo
echo "== Lab 6 · Acceptance (Lambda + branching workflow that ran) =="
assert_success "Lambda function '$FN' exists" aws lambda get-function --function-name "$FN"

SM_ARN=$(aws stepfunctions list-state-machines \
           --query "stateMachines[?name=='${SM}'].stateMachineArn | [0]" --output text 2>/dev/null)
assert_contains "State machine '$SM' exists" "${SM_ARN:-none}" "stateMachine"

DEF=$(aws stepfunctions describe-state-machine --state-machine-arn "$SM_ARN" --query definition --output text 2>/dev/null)
assert_contains "workflow has a Choice (health gate)"   "$DEF" "Choice"
assert_contains "workflow has a Retry on the task"      "$DEF" "Retry"

STATUS=$(aws stepfunctions list-executions --state-machine-arn "$SM_ARN" --max-items 1 \
           --query 'executions[0].status' --output text 2>/dev/null)
assert_eq "latest execution SUCCEEDED" "SUCCEEDED" "$STATUS"

EXEC_ARN=$(aws stepfunctions list-executions --state-machine-arn "$SM_ARN" --max-items 1 \
             --query 'executions[0].executionArn' --output text 2>/dev/null)
assert_contains "execution output shows a healthy validation" \
  "$(aws stepfunctions describe-execution --execution-arn "$EXEC_ARN" --query output --output text 2>/dev/null | json_compact)" \
  '"status":"ok"'

summary
