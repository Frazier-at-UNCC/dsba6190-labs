"""Lab 6 — validation Lambda invoked by the Step Functions pipeline.

Counts objects in the raw zone and returns a status the state machine can branch
on. Demonstrates a real orchestrated task (not a no-op) using the LabRole's S3
access.
"""
import boto3


def handler(event, context):
    bucket = event["bucket"]
    s3 = boto3.client("s3")
    resp = s3.list_objects_v2(Bucket=bucket, Prefix="raw/")
    count = resp.get("KeyCount", 0)
    return {"status": "ok" if count > 0 else "empty", "raw_objects": count}
