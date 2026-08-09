# Lab 14 — Security: Encryption & Secrets Management

**Course:** DSBA 6910 · **Week 14 (Domain 4)** · **CLO 7** · **DEA-C01:** D4 (4.1.3, 4.2.2, 4.3.2, 4.3.4)
**Estimated time:** 55–80 min · **Cost:** $0 locally (on AWS: ~$1/mo per KMS key, $0.40/mo per secret)
**Prerequisite:** Lab 1 complete.

## The situation — The audit found a password in the repo

A security review found a database password committed in a helper script, and asked two follow-up questions: what else is stored in the clear, and who can read the curated zone. You have been given a week.

**Done when:** no credential is in source control, sensitive output is unreadable without a key you control, key rotation is on, and you can name the minimum permissions an analyst actually needs.

## Learning objectives

1. Create and use a **customer-managed KMS key** to encrypt data at rest.
2. Store and retrieve credentials in **AWS Secrets Manager** (never hard-code secrets).
3. Apply **SSE-KMS** encryption to an S3 object and verify it.
4. Reason about least privilege, key policies, and where secrets belong.

> **Environment note (verified):** KMS performs **real cryptography** locally — `Encrypt`, `Decrypt`, `GenerateDataKey`, and rotation all genuinely work, so you can verify a full round trip rather than trust a status field. Server-side encryption headers (SSE-KMS) are accepted but not reported back by `head-object`, so this lab teaches **client-side** encryption instead: you encrypt before upload, S3 only ever holds ciphertext, and you prove it by decrypting. That is the stronger of the two models anyway — with SSE-KMS the service sees your plaintext on the way in.
>
> **Lake Formation and Macie** are not part of the local environment, so fine-grained lake permissions and automated PII discovery are covered by instructor demo plus a design exercise.

## Background

Two security primitives every pipeline needs:
- **Encryption at rest** via **AWS KMS** — a managed key service. You reference a key; AWS handles the cryptography. S3 objects encrypted with **SSE-KMS** are unreadable without `kms:Decrypt`.
- **Secrets management** — database passwords and API keys go in **Secrets Manager** (encrypted, rotatable, auditable), *never* in code, config files, or S3 objects.

## Steps

Set your environment:
```bash
source labs/_harness/env.sh
ALIAS="alias/dsba6910-${LAB_STUDENT_ID}"
SECRET="dsba6910/${LAB_STUDENT_ID}/db-cred"
```

**1. Create a KMS key and a friendly alias:**
```bash
KEY_ID=$(aws kms create-key --description "DSBA6910 lab data key" --query 'KeyMetadata.KeyId' --output text)
aws kms create-alias --alias-name "$ALIAS" --target-key-id "$KEY_ID"
```

**2. Store a credential in Secrets Manager** (not in code!):
```bash
aws secretsmanager create-secret --name "$SECRET" \
  --secret-string '{"username":"analytics_ro","password":"CHANGE_ME_ROTATE"}'
```
Retrieve it the way an app would:
```bash
aws secretsmanager get-secret-value --secret-id "$SECRET" --query SecretString --output text
```

**3. Encrypt a note with your key, then store only the ciphertext:**
```bash
NOTE="Credentials live in Secrets Manager (${SECRET}), not in this file."
CIPHERTEXT=$(aws kms encrypt --key-id "$KEY_ID" \
  --plaintext "$(printf '%s' "$NOTE" | base64)" \
  --query CiphertextBlob --output text)
printf '%s' "$CIPHERTEXT" | aws s3 cp - "s3://${LAB_BUCKET}/secure/creds-note.enc"
```
Confirm S3 is holding ciphertext and nothing else:
```bash
aws s3 cp "s3://${LAB_BUCKET}/secure/creds-note.enc" -
```

**4. Decrypt it back** and prove the round trip:
```bash
aws s3 cp "s3://${LAB_BUCKET}/secure/creds-note.enc" - \
  | { read -r blob; aws kms decrypt --ciphertext-blob "$blob" \
        --query Plaintext --output text; } | base64 --decode
```

> **Client-side vs. server-side.** You just did **client-side** encryption: the
> plaintext never left your machine and S3 only ever held ciphertext. With
> **SSE-KMS** you hand S3 the plaintext and it encrypts on arrival — simpler, but
> the service sees your data. Which is appropriate depends on whether your threat
> model includes the storage provider.

**5. Envelope encryption for real payloads.** KMS refuses anything over 4 KB, so
you cannot encrypt a data file this way. The standard pattern:
```bash
aws kms generate-data-key --key-id "$KEY_ID" --key-spec AES_256 \
  --query '{plaintext_len: length(Plaintext), wrapped_len: length(CiphertextBlob)}'
```
KMS returns the same key twice — once in the clear, once wrapped. You encrypt the
payload locally with the plaintext copy, **discard it from memory**, and store the
wrapped copy next to the data. Decrypting means asking KMS to unwrap the key
first. That wrapped data key is exactly what SSE-KMS stores in object metadata on
your behalf.

**6. (Analysis) Least privilege.** Write, in your notes, a *minimal* IAM policy
that would let a read-only analyst query the curated zone and decrypt with this
key — and nothing more. Name the specific actions and the specific resource ARNs.

## Your call

**Decide client-side or server-side encryption for your curated zone** and defend it. Then write the minimum IAM policy a read-only analyst needs — name the actions and the resource ARNs, not 'ReadOnlyAccess'.

Record your decision and reasoning in your capstone notes — the architecture-decision report is built from these.

## Self-check ✅

```bash
./test.sh
```
Expected: `8 passed, 0 failed` (key + rotation enabled, secret stored + retrievable, SSE-KMS object).

## Cleanup & cost ⚠️ (do this — these bill while they exist)

```bash
aws s3api delete-object --bucket "$BUCKET" --key secure/creds-note.txt
aws secretsmanager delete-secret --secret-id "$SECRET" --force-delete-without-recovery
aws kms delete-alias --alias-name "$ALIAS"
aws kms schedule-key-deletion --key-id "$KEY_ID" --pending-window-in-days 7
```
(KMS keys can only be *scheduled* for deletion — 7-day minimum window; the key stops being usable immediately.) **Stop** the emulator between sessions: `./labs/_harness/ministack.sh down`.

## Submit

Submit `./test.sh` output (**8 passed**) and your least-privilege policy from step 4.

> **Reflection (graded):** A teammate suggests storing the DB password as an S3 object encrypted with KMS instead of in Secrets Manager. Give two concrete reasons Secrets Manager is the better choice.
