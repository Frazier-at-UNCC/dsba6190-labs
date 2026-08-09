#!/usr/bin/env python3
"""Materialize an Athena query result as a catalogued Parquet table.

This is the hand-built equivalent of Athena's `CREATE TABLE ... AS SELECT`
(CTAS). Athena's CTAS does three things in one statement:

  1. run the query,
  2. write the result to S3 in a columnar format,
  3. register the result as a table in the Glue Data Catalog.

Here each step is explicit and done through ordinary AWS APIs, which makes the
seam between *compute* (Athena), *storage* (S3) and *catalog* (Glue) visible
instead of hiding it behind one statement.

Usage:
    materialize.py --database DB --table NAME --location s3://bucket/prefix/ \
                   --sql "SELECT ..." [--partition-by col]
"""

from __future__ import annotations

import argparse
import io
import sys
import time
import urllib.parse

import boto3
import pandas as pd

# Athena result types -> (pandas dtype conversion, Glue column type)
TYPE_MAP = {
    "bigint": ("Int64", "bigint"),
    "integer": ("Int64", "int"),
    "int": ("Int64", "int"),
    "smallint": ("Int64", "smallint"),
    "tinyint": ("Int64", "tinyint"),
    "double": ("float64", "double"),
    "float": ("float64", "float"),
    "real": ("float64", "float"),
    "decimal": ("float64", "decimal(38,9)"),
    "boolean": ("boolean", "boolean"),
}


def run_query(athena, sql: str, database: str, output: str) -> str:
    ctx = {"Database": database} if database else {}
    qid = athena.start_query_execution(
        QueryString=sql,
        QueryExecutionContext=ctx,
        ResultConfiguration={"OutputLocation": output},
    )["QueryExecutionId"]

    for _ in range(120):
        status = athena.get_query_execution(QueryExecutionId=qid)["QueryExecution"]["Status"]
        state = status["State"]
        if state == "SUCCEEDED":
            return qid
        if state in ("FAILED", "CANCELLED"):
            raise SystemExit(f"query {state}: {status.get('StateChangeReason', '')}")
        time.sleep(1)
    raise SystemExit("query timed out")


def fetch_dataframe(athena, qid: str) -> tuple[pd.DataFrame, list[tuple[str, str]]]:
    """Page through the result set and return it as a typed DataFrame."""
    pages = athena.get_paginator("get_query_results").paginate(QueryExecutionId=qid)

    columns: list[str] = []
    athena_types: list[str] = []
    rows: list[list[str | None]] = []
    first = True

    for page in pages:
        result = page["ResultSet"]
        if first:
            info = result["ResultSetMetadata"]["ColumnInfo"]
            columns = [c["Name"] for c in info]
            athena_types = [c["Type"].lower() for c in info]
        for i, row in enumerate(result["Rows"]):
            values = [cell.get("VarCharValue") for cell in row["Data"]]
            # Athena puts a header row at the top of the result. AWS sends it
            # only on the first page; the local emulator repeats it on every
            # page, so drop any leading row that is exactly the column names
            # rather than trusting the page index. Without this, a result large
            # enough to paginate silently gains one bogus row per page.
            if i == 0 and values == columns:
                continue
            rows.append(values)
        first = False

    frame = pd.DataFrame(rows, columns=columns)
    glue_columns: list[tuple[str, str]] = []
    for name, atype in zip(columns, athena_types):
        base = atype.split("(")[0]
        pandas_dtype, glue_type = TYPE_MAP.get(base, (None, "string"))
        if pandas_dtype:
            frame[name] = pd.to_numeric(frame[name], errors="coerce").astype(pandas_dtype)
        glue_columns.append((name, glue_type))
    return frame, glue_columns


def purge_prefix(s3, bucket: str, prefix: str) -> None:
    """Delete every version under the prefix so a re-run cannot double-count."""
    paginator = s3.get_paginator("list_object_versions")
    for page in paginator.paginate(Bucket=bucket, Prefix=prefix):
        targets = [
            {"Key": item["Key"], "VersionId": item["VersionId"]}
            for key in ("Versions", "DeleteMarkers")
            for item in page.get(key, [])
        ]
        if targets:
            s3.delete_objects(Bucket=bucket, Delete={"Objects": targets, "Quiet": True})


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--database", required=True)
    ap.add_argument("--table", required=True)
    ap.add_argument("--location", required=True, help="s3://bucket/prefix/")
    ap.add_argument("--sql", required=True)
    ap.add_argument("--partition-by", default=None)
    ap.add_argument("--results", default=None, help="Athena result staging location")
    args = ap.parse_args()

    parsed = urllib.parse.urlparse(args.location)
    bucket, prefix = parsed.netloc, parsed.path.lstrip("/").rstrip("/") + "/"

    athena = boto3.client("athena")
    s3 = boto3.client("s3")
    glue = boto3.client("glue")

    staging = args.results or f"s3://{bucket}/athena-results/"
    qid = run_query(athena, args.sql, args.database, staging)
    frame, glue_columns = fetch_dataframe(athena, qid)
    print(f"   query returned {len(frame)} row(s), {len(glue_columns)} column(s)")

    purge_prefix(s3, bucket, prefix)

    part_col = args.partition_by
    if part_col:
        if part_col not in frame.columns:
            raise SystemExit(f"--partition-by '{part_col}' is not in the result columns")
        # Hive layout: the partition value lives in the path, not in the file.
        for value, group in frame.groupby(part_col, dropna=False):
            buf = io.BytesIO()
            group.drop(columns=[part_col]).to_parquet(buf, index=False)
            key = f"{prefix}{part_col}={value}/data.parquet"
            s3.put_object(Bucket=bucket, Key=key, Body=buf.getvalue())
            print(f"   wrote s3://{bucket}/{key} ({len(group)} rows)")
        data_cols = [(n, t) for n, t in glue_columns if n != part_col]
        part_keys = [(n, t) for n, t in glue_columns if n == part_col]
    else:
        buf = io.BytesIO()
        frame.to_parquet(buf, index=False)
        key = f"{prefix}data.parquet"
        s3.put_object(Bucket=bucket, Key=key, Body=buf.getvalue())
        print(f"   wrote s3://{bucket}/{key}")
        data_cols, part_keys = glue_columns, []

    table_input = {
        "Name": args.table,
        "TableType": "EXTERNAL_TABLE",
        "Parameters": {"classification": "parquet", "EXTERNAL": "TRUE"},
        "StorageDescriptor": {
            "Location": args.location,
            "InputFormat": "org.apache.hadoop.hive.ql.io.parquet.MapredParquetInputFormat",
            "OutputFormat": "org.apache.hadoop.hive.ql.io.parquet.MapredParquetOutputFormat",
            "SerdeInfo": {
                "SerializationLibrary":
                    "org.apache.hadoop.hive.ql.io.parquet.serde.ParquetHiveSerDe"
            },
            "Columns": [{"Name": n, "Type": t} for n, t in data_cols],
        },
    }
    if part_keys:
        table_input["PartitionKeys"] = [{"Name": n, "Type": t} for n, t in part_keys]

    try:
        glue.delete_table(DatabaseName=args.database, Name=args.table)
    except glue.exceptions.EntityNotFoundException:
        pass
    glue.create_table(DatabaseName=args.database, TableInput=table_input)
    print(f"   registered {args.database}.{args.table}")


if __name__ == "__main__":
    sys.exit(main())
