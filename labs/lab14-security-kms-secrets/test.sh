#!/usr/bin/env bash
# Lab 14 acceptance test — Security: KMS encryption + Secrets Manager.
#
# Run:  LAB_STUDENT_ID=<your-id> ./test.sh
#
# RED before the lab: no key, no secret, no encrypted object. GREEN: a customer-
# managed KMS key + alias exist, a secret is stored, and an S3 object is
# encrypted with the key (SSE-KMS).

# shellcheck disable=SC1091
source "$(dirname "$0")/../_harness/env.sh"

ALIAS="alias/dsba6910-${LAB_STUDENT_ID}"
SECRET="dsba6910/${LAB_STUDENT_ID}/db-cred"

echo "== Lab 14 · Preflight =="
assert_success "data-lake bucket exists" aws s3api head-bucket --bucket "$LAB_BUCKET"

echo
echo "== Lab 14 · Capability probes (create is the unknown) =="
probe "KMS: list keys"                 aws kms list-keys
probe "Secrets Manager: list secrets"  aws secretsmanager list-secrets

echo
echo "== Lab 14 · Acceptance (key + secret + encrypted object) =="
KEY_ID=$(aws kms describe-key --key-id "$ALIAS" --query 'KeyMetadata.KeyId' --output text 2>/dev/null)
assert_success "KMS key alias '$ALIAS' exists"      aws kms describe-key --key-id "$ALIAS"
assert_eq "KMS key rotation is enabled" "True" \
  "$(aws kms get-key-rotation-status --key-id "$KEY_ID" --query KeyRotationEnabled --output text 2>/dev/null)"
assert_success "Secret '$SECRET' exists"            aws secretsmanager describe-secret --secret-id "$SECRET"
assert_contains "secret value is retrievable (username present)" \
  "$(aws secretsmanager get-secret-value --secret-id "$SECRET" --query SecretString --output text 2>/dev/null)" \
  "analytics_ro"
assert_s3_object_exists "encrypted note is stored in S3" "$LAB_BUCKET" "secure/creds-note.enc"
assert_eq "stored object is ciphertext, not plaintext" "no" \
  "$(aws s3 cp "s3://${LAB_BUCKET}/secure/creds-note.enc" - 2>/dev/null \
     | grep -qi 'Secrets Manager' && echo yes || echo no)"
assert_contains "ciphertext decrypts back to the original note" \
  "$(aws s3 cp "s3://${LAB_BUCKET}/secure/creds-note.enc" - 2>/dev/null \
     | { read -r blob; aws kms decrypt --ciphertext-blob "$blob" \
           --query Plaintext --output text 2>/dev/null; } | base64 --decode 2>/dev/null)" \
  "Secrets Manager"

summary
