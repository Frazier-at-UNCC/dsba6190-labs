#!/usr/bin/env python3
"""Infer a table schema from files in S3 and register it in the Glue catalog.

This is what a Glue crawler does, written out. A crawler:

  1. lists the objects under a target prefix,
  2. samples one or more of them to work out the columns and their types,
  3. writes (or updates) a table definition in the Data Catalog,
  4. records whether the run succeeded.

Steps 1-3 are the interesting part and they are all ordinary API calls plus a
type guess. Doing it by hand makes two things concrete that a managed crawler
hides: the inference is a *heuristic over a sample*, and the resulting table is
just metadata — no data is read, moved, or rewritten when you query it later.

Usage:
    infer_schema.py --bucket B --prefix raw/events/ --database DB --table trips
"""

from __future__ import annotations

import argparse
import csv
import io

import boto3

# How many data rows to sample before deciding a column's type. A real crawler
# samples too — which is why a column that is integral in the first 1,000 rows
# and decimal in row 1,001 can be catalogued with the wrong type.
SAMPLE_ROWS = 1000


def looks_like_int(value: str) -> bool:
    try:
        int(value)
        return True
    except ValueError:
        return False


def looks_like_float(value: str) -> bool:
    try:
        float(value)
        return True
    except ValueError:
        return False


def infer_column_type(values: list[str]) -> str:
    """Widen from the narrowest type that fits every non-empty sampled value."""
    seen = [v for v in values if v not in ("", None)]
    if not seen:
        return "string"
    if all(looks_like_int(v) for v in seen):
        return "bigint"
    if all(looks_like_float(v) for v in seen):
        return "double"
    return "string"


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--bucket", required=True)
    ap.add_argument("--prefix", required=True)
    ap.add_argument("--database", required=True)
    ap.add_argument("--table", required=True)
    args = ap.parse_args()

    s3 = boto3.client("s3")
    glue = boto3.client("glue")

    # 1. List the target prefix and pick a file to sample.
    listing = s3.list_objects_v2(Bucket=args.bucket, Prefix=args.prefix)
    csv_keys = [
        obj["Key"] for obj in listing.get("Contents", []) if obj["Key"].endswith(".csv")
    ]
    if not csv_keys:
        raise SystemExit(f"no .csv objects under s3://{args.bucket}/{args.prefix}")
    sample_key = csv_keys[0]
    print(f"   sampling s3://{args.bucket}/{sample_key} "
          f"({len(csv_keys)} file(s) under the prefix)")

    # 2. Read the header and a bounded sample of rows, then infer each type.
    body = s3.get_object(Bucket=args.bucket, Key=sample_key)["Body"].read()
    reader = csv.reader(io.StringIO(body.decode("utf-8")))
    header = next(reader)
    sample: list[list[str]] = []
    for i, row in enumerate(reader):
        if i >= SAMPLE_ROWS:
            break
        sample.append(row)

    columns = []
    for index, name in enumerate(header):
        values = [row[index] for row in sample if index < len(row)]
        col_type = infer_column_type(values)
        columns.append({"Name": name.strip(), "Type": col_type})
        print(f"     {name.strip():<20} -> {col_type}")

    # 3. Write the table definition into the catalog.
    table_input = {
        "Name": args.table,
        "TableType": "EXTERNAL_TABLE",
        "Parameters": {
            "classification": "csv",
            "EXTERNAL": "TRUE",
            # Record how the schema was produced, the way a crawler stamps its
            # own name onto the tables it creates.
            "discovered_by": "infer_schema.py",
        },
        "StorageDescriptor": {
            "Location": f"s3://{args.bucket}/{args.prefix}",
            "InputFormat": "org.apache.hadoop.mapred.TextInputFormat",
            "OutputFormat": "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat",
            "SerdeInfo": {
                "SerializationLibrary":
                    "org.apache.hadoop.hive.serde2.lazy.LazySimpleSerDe",
                "Parameters": {"field.delim": ",", "skip.header.line.count": "1"},
            },
            "Columns": columns,
        },
    }

    try:
        glue.delete_table(DatabaseName=args.database, Name=args.table)
    except glue.exceptions.EntityNotFoundException:
        pass
    glue.create_table(DatabaseName=args.database, TableInput=table_input)
    print(f"   catalogued {args.database}.{args.table} with {len(columns)} columns")


if __name__ == "__main__":
    main()
