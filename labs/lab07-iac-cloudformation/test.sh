#!/usr/bin/env bash
# Lab 7 acceptance test — Infrastructure as Code with AWS CloudFormation.
#
# Run:  LAB_STUDENT_ID=<your-id> ./test.sh
#
# RED before the lab: no stack. GREEN: the CloudFormation stack is deployed
# (CREATE/UPDATE_COMPLETE) and its declared resources exist.

# shellcheck disable=SC1091
source "$(dirname "$0")/../_harness/env.sh"

STACK="dsba6910-${LAB_STUDENT_ID}-pipeline"
LG="/dsba6910/${LAB_STUDENT_ID}/iac-pipeline"

echo "== Lab 7 · Preflight =="
assert_success "data-lake bucket exists" aws s3api head-bucket --bucket "$LAB_BUCKET"

echo
echo "== Lab 7 · Capability probes =="
probe "CloudFormation: list stacks" aws cloudformation list-stacks

echo
echo "== Lab 7 · Acceptance (stack deployed + resources exist) =="
STATUS=$(aws cloudformation describe-stacks --stack-name "$STACK" \
           --query 'Stacks[0].StackStatus' --output text 2>/dev/null)
assert_contains "Stack '$STACK' reached *_COMPLETE" "${STATUS:-none}" "COMPLETE"
assert_ge "Stack manages >= 2 resources" \
  "$(aws cloudformation list-stack-resources --stack-name "$STACK" --query 'length(StackResourceSummaries)' --output text 2>/dev/null)" 2
assert_contains "Stack exposes a TopicArn output" \
  "$(aws cloudformation describe-stacks --stack-name "$STACK" --query 'Stacks[0].Outputs' --output text 2>/dev/null)" \
  "arn:aws:sns"
assert_ge "Stack-managed log group exists" \
  "$(aws logs describe-log-groups --log-group-name-prefix "$LG" --query 'length(logGroups)' --output text 2>/dev/null)" 1

summary
