"""Lab 3 — batch ingestion Lambda.

Reads the raw CSV, writes newline-delimited JSON to raw/ingested/, AND writes a
run manifest (ingestion metadata) — the kind of provenance a real pipeline keeps.
Reads a PIPELINE_STAGE environment variable to show config-driven behavior.
Standard library + boto3 only (both in the Lambda runtime).
"""
import csv
import io
import json
import os

import boto3

# Each dataset names its money column differently; the function is configured
# with the column name rather than assuming one source's schema.
AMOUNT_COL = os.environ.get("AMOUNT_COL", "fare_amount")


def handler(event, context):
    bucket = event["bucket"]
    s3 = boto3.client("s3")

    obj = s3.get_object(Bucket=bucket, Key=os.environ.get("RAW_KEY", "raw/events/events.csv"))
    rows = list(csv.DictReader(io.StringIO(obj["Body"].read().decode("utf-8"))))

    # 1) Land the data as JSON Lines.
    body = "\n".join(json.dumps(r) for r in rows).encode("utf-8")
    s3.put_object(Bucket=bucket, Key="raw/ingested/events.jsonl", Body=body)

    # 2) Write an ingestion manifest (row count, a measure, and the stage).
    manifest = {
        "source": os.environ.get("RAW_KEY", "raw/events/events.csv"),
        "target": "raw/ingested/events.jsonl",
        "ingested_rows": len(rows),
        "total_fare": round(sum(float(r[AMOUNT_COL] or 0) for r in rows), 2),
        "pipeline_stage": os.environ.get("PIPELINE_STAGE", "dev"),
    }
    s3.put_object(
        Bucket=bucket,
        Key="raw/ingested/_manifest.json",
        Body=json.dumps(manifest).encode("utf-8"),
    )
    return manifest
