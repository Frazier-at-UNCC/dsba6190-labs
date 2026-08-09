#!/usr/bin/env bash
# DSBA 6910 — S3 helpers.

# s3_purge_prefix <bucket> <prefix>
#
# Permanently remove EVERY object version and delete marker under a prefix.
#
# Why this exists, and why `aws s3 rm --recursive` is not enough: the data-lake
# bucket has versioning enabled (Lab 1). In a versioned bucket a delete is
# logical — it writes a delete marker and keeps the old version. `aws s3 ls`
# hides those old versions, but the bytes are still there, still billable, and
# still visible to any engine that reads the underlying storage. Re-running a
# job that overwrites its output therefore leaves the previous run's files
# behind, and a query over that prefix silently double-counts.
#
# This is real AWS behavior, not an emulator quirk: purging versions is the
# documented way to actually empty a versioned prefix.
s3_purge_prefix() {
  local bucket="$1" prefix="$2"
  aws s3api list-object-versions --bucket "$bucket" --prefix "$prefix" --output json 2>/dev/null \
    | BUCKET="$bucket" PREFIX="$prefix" python3 -c '
import json, os, subprocess, sys

raw = sys.stdin.read().strip()
if not raw:
    sys.exit(0)
doc = json.loads(raw)
bucket, prefix = os.environ["BUCKET"], os.environ["PREFIX"]
items = (doc.get("Versions") or []) + (doc.get("DeleteMarkers") or [])
for item in items:
    subprocess.run(
        ["aws", "s3api", "delete-object", "--bucket", bucket,
         "--key", item["Key"], "--version-id", item["VersionId"]],
        capture_output=True,
    )
print(f"   purged {len(items)} object version(s) under s3://{bucket}/{prefix}")
'
}
