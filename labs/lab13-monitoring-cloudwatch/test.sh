#!/usr/bin/env bash
# Lab 13 acceptance test — Operations & monitoring with Amazon CloudWatch.
#
# Run:  LAB_STUDENT_ID=<your-id> ./test.sh
#
# RED before the lab: no log group, no custom metric alarm. GREEN: a pipeline log
# group exists and an alarm watches a custom pipeline metric.

# shellcheck disable=SC1091
source "$(dirname "$0")/../_harness/env.sh"

LG="/dsba6910/${LAB_STUDENT_ID}/pipeline"
ALARM="dsba6910-${LAB_STUDENT_ID}-rows-low"
DASH="dsba6910-${LAB_STUDENT_ID}-pipeline"

echo "== Lab 13 · Preflight =="
assert_success "data-lake bucket exists" aws s3api head-bucket --bucket "$LAB_BUCKET"

echo
echo "== Lab 13 · Capability probes =="
probe "CloudWatch: describe alarms"      aws cloudwatch describe-alarms
probe "CloudWatch Logs: describe groups" aws logs describe-log-groups

echo
echo "== Lab 13 · Acceptance (log group + metric alarm) =="
assert_ge "CloudWatch log group '$LG' exists" \
  "$(aws logs describe-log-groups --log-group-name-prefix "$LG" --query 'length(logGroups)' --output text 2>/dev/null)" 1
assert_ge "log stream has >= 1 event" \
  "$(aws logs get-log-events --log-group-name "$LG" --log-stream-name run-001 --query 'length(events)' --output text 2>/dev/null)" 1
assert_ge "Metric alarm '$ALARM' exists" \
  "$(aws cloudwatch describe-alarms --alarm-names "$ALARM" --query 'length(MetricAlarms)' --output text 2>/dev/null)" 1
assert_success "CloudWatch dashboard '$DASH' exists" \
  aws cloudwatch get-dashboard --dashboard-name "$DASH"

summary
