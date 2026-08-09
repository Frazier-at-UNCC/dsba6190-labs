#!/usr/bin/env bash
# DSBA 6910 — lab test harness (bash + AWS CLI)
# Assertion helpers sourced by each lab's test.sh.
# NOTE: intentionally NO `set -e` — we run every assertion and report a summary.

# Colors (disabled when not a TTY, e.g. CI / redirected output)
if [ -t 1 ]; then
  _R=$'\033[31m'; _G=$'\033[32m'; _Y=$'\033[33m'; _B=$'\033[34m'; _0=$'\033[0m'
else
  _R=""; _G=""; _Y=""; _B=""; _0=""
fi

PASS_COUNT=0
FAIL_COUNT=0
PROBE_ALLOW=0
PROBE_DENY=0

pass() { PASS_COUNT=$((PASS_COUNT + 1)); printf '%s  PASS%s  %s\n' "$_G" "$_0" "$1"; }
fail() {
  FAIL_COUNT=$((FAIL_COUNT + 1))
  printf '%s  FAIL%s  %s\n' "$_R" "$_0" "$1"
  [ -n "${2:-}" ] && printf '          %s↳ %s%s\n' "$_Y" "$2" "$_0"
  return 0
}

# assert_success "description" cmd [args...]
assert_success() {
  local desc="$1"; shift
  local out
  if out=$("$@" 2>&1); then
    pass "$desc"
  else
    fail "$desc" "$(printf '%s' "$out" | head -1)"
  fi
}

# assert_eq "description" expected actual
assert_eq() {
  if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "expected [$2] but got [$3]"; fi
}

# assert_ge "description" actual threshold  (numeric >=)
assert_ge() {
  if [ -n "$2" ] && [ "$2" -ge "$3" ] 2>/dev/null; then
    pass "$1"
  else
    fail "$1" "expected >= $3 but got [${2:-}]"
  fi
}

# json_compact — read JSON on stdin, print it with no insignificant whitespace.
# Services are free to choose their own JSON spacing (`{"a": 1}` vs `{"a":1}`),
# so string-matching a raw payload tests the formatter, not the data. Compact
# first, then match.
json_compact() {
  python3 -c 'import json,sys
raw = sys.stdin.read().strip()
print(json.dumps(json.loads(raw), separators=(",", ":")) if raw else "")' 2>/dev/null
}

# assert_contains "description" haystack needle
assert_contains() {
  case "$2" in
    *"$3"*) pass "$1" ;;
    *) fail "$1" "[$2] does not contain [$3]" ;;
  esac
}

# assert_s3_object_exists "description" bucket key
assert_s3_object_exists() {
  if aws s3api head-object --bucket "$2" --key "$3" >/dev/null 2>&1; then
    pass "$1"
  else
    fail "$1" "s3://$2/$3 not found"
  fi
}

# assert_s3_prefix_nonempty "description" bucket prefix
assert_s3_prefix_nonempty() {
  local n
  n=$(aws s3api list-objects-v2 --bucket "$2" --prefix "$3" --max-items 1 \
        --query 'length(Contents)' --output text 2>/dev/null)
  if [ -z "$n" ] || [ "$n" = "None" ] || [ "$n" = "0" ]; then
    fail "$1" "no objects under s3://$2/$3"
  else
    pass "$1"
  fi
}

# probe "description" cmd [args...]
# Capability probe: records whether an operation is ALLOWED or DENIED in this
# Learner Lab, WITHOUT failing the acceptance suite. This is how we surface
# environment limitations before students hit them.
probe() {
  local desc="$1"; shift
  local out
  if out=$("$@" 2>&1); then
    PROBE_ALLOW=$((PROBE_ALLOW + 1))
    printf '%s  PROBE%s %sALLOWED%s %s\n' "$_B" "$_0" "$_G" "$_0" "$desc"
  else
    PROBE_DENY=$((PROBE_DENY + 1))
    if printf '%s' "$out" | grep -qiE 'AccessDenied|not authorized|UnauthorizedOperation|explicit deny|is not authorized'; then
      printf '%s  PROBE%s %sDENIED %s %s\n' "$_B" "$_0" "$_R" "$_0" "$desc"
    else
      printf '%s  PROBE%s %sERROR  %s %s\n' "$_B" "$_0" "$_Y" "$_0" "$desc"
    fi
    printf '          %s↳ %s%s\n' "$_Y" "$(printf '%s' "$out" | head -1)" "$_0"
  fi
}

summary() {
  echo
  printf '  %s%d passed%s, %s%d failed%s  (probes: %d allowed, %d denied/error)\n' \
    "$_G" "$PASS_COUNT" "$_0" "$_R" "$FAIL_COUNT" "$_0" "$PROBE_ALLOW" "$PROBE_DENY"
  [ "$FAIL_COUNT" -eq 0 ]
}
