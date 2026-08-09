#!/usr/bin/env python3
"""Convert a raw dataset in S3 to columnar Parquet and catalogue the result.

This is a *format conversion job*, not a query. The distinction matters and the
labs keep the two separate:

  * `athena_ctas` (materialize.py) runs SQL in the query engine and persists a
    small result — dimensions, aggregates, serving tables. The result set has to
    travel back through the query API, so it belongs to queries that reduce.

  * this job rewrites a whole dataset. Nothing is aggregated, so pulling every
    row back through a query API would be the wrong shape and needlessly slow.
    A real pipeline uses a transformation job here — Glue Spark at scale
    (Lab 5), pyarrow at this one.

Usage:
    convert.py --source s3://bucket/raw/events/ --target s3://bucket/curated/x/ \
               --database DB --table events_parquet [--partition-by category] \
               [--columns record_id,zone,amount]
"""

from __future__ import annotations

import argparse
import io
import os
import sys
import urllib.parse

import boto3
import pyarrow as pa
import pyarrow.csv as pacsv
import pyarrow.parquet as pq

# Arrow type -> Glue/Hive column type.
GLUE_TYPES = [
    (pa.types.is_boolean, "boolean"),
    (pa.types.is_integer, "bigint"),
    (pa.types.is_floating, "double"),
    (pa.types.is_decimal, "decimal(38,9)"),
    (pa.types.is_timestamp, "timestamp"),
    (pa.types.is_date, "date"),
]


def glue_type(arrow_type: pa.DataType) -> str:
    for predicate, name in GLUE_TYPES:
        if predicate(arrow_type):
            return name
    return "string"


def split_s3(uri: str) -> tuple[str, str]:
    parsed = urllib.parse.urlparse(uri)
    return parsed.netloc, parsed.path.lstrip("/")


def purge_prefix(s3, bucket: str, prefix: str) -> None:
    """Remove every version under the prefix.

    The data-lake bucket is versioned, so a plain delete leaves the previous
    run's objects in place and a later scan of this prefix would read both.
    """
    paginator = s3.get_paginator("list_object_versions")
    for page in paginator.paginate(Bucket=bucket, Prefix=prefix):
        targets = [
            {"Key": item["Key"], "VersionId": item["VersionId"]}
            for key in ("Versions", "DeleteMarkers")
            for item in page.get(key, [])
        ]
        if targets:
            s3.delete_objects(Bucket=bucket, Delete={"Objects": targets, "Quiet": True})


def read_source(s3, bucket: str, prefix: str) -> pa.Table:
    """Read every CSV object under the prefix into one Arrow table."""
    keys = []
    for page in s3.get_paginator("list_objects_v2").paginate(Bucket=bucket, Prefix=prefix):
        keys += [o["Key"] for o in page.get("Contents", []) if o["Key"].endswith(".csv")]
    if not keys:
        raise SystemExit(f"no .csv objects under s3://{bucket}/{prefix}")

    tables = []
    for key in sorted(keys):
        body = s3.get_object(Bucket=bucket, Key=key)["Body"].read()
        tables.append(pacsv.read_csv(io.BytesIO(body)))
        print(f"   read s3://{bucket}/{key} ({tables[-1].num_rows:,} rows)")
    return pa.concat_tables(tables) if len(tables) > 1 else tables[0]


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--source", required=True, help="s3://bucket/prefix/ of raw CSV")
    ap.add_argument("--target", required=True, help="s3://bucket/prefix/ for Parquet")
    ap.add_argument("--database", required=True)
    ap.add_argument("--table", required=True)
    ap.add_argument("--partition-by", default=None)
    ap.add_argument("--columns", default=None, help="comma-separated projection")
    args = ap.parse_args()

    s3 = boto3.client("s3")
    glue = boto3.client("glue")

    src_bucket, src_prefix = split_s3(args.source)
    dst_bucket, dst_prefix = split_s3(args.target)
    if dst_prefix and not dst_prefix.endswith("/"):
        dst_prefix += "/"

    table = read_source(s3, src_bucket, src_prefix)
    if args.columns:
        table = table.select([c.strip() for c in args.columns.split(",") if c.strip()])

    purge_prefix(s3, dst_bucket, dst_prefix)

    part_col = args.partition_by
    if part_col and part_col not in table.column_names:
        raise SystemExit(f"--partition-by '{part_col}' is not a column in the source")

    written = 0
    if part_col:
        # Hive layout: the partition value lives in the path, not in the file,
        # so a reader can skip whole directories without opening them.
        for value in table.column(part_col).unique().to_pylist():
            mask = pa.compute.equal(table.column(part_col), pa.scalar(value))
            part = table.filter(mask).drop_columns([part_col])
            buf = io.BytesIO()
            pq.write_table(part, buf, compression="snappy")
            label = "__HIVE_DEFAULT_PARTITION__" if value is None else value
            key = f"{dst_prefix}{part_col}={label}/data.parquet"
            s3.put_object(Bucket=dst_bucket, Key=key, Body=buf.getvalue())
            written += part.num_rows
            print(f"   wrote s3://{dst_bucket}/{key} ({part.num_rows:,} rows)")
        schema = table.drop_columns([part_col]).schema
    else:
        buf = io.BytesIO()
        pq.write_table(table, buf, compression="snappy")
        key = f"{dst_prefix}data.parquet"
        s3.put_object(Bucket=dst_bucket, Key=key, Body=buf.getvalue())
        written = table.num_rows
        size_mb = buf.getbuffer().nbytes / 1e6
        print(f"   wrote s3://{dst_bucket}/{key} ({written:,} rows, {size_mb:.1f} MB Parquet)")
        schema = table.schema

    table_input = {
        "Name": args.table,
        "TableType": "EXTERNAL_TABLE",
        "Parameters": {"classification": "parquet", "EXTERNAL": "TRUE"},
        "StorageDescriptor": {
            "Location": args.target,
            "InputFormat": "org.apache.hadoop.hive.ql.io.parquet.MapredParquetInputFormat",
            "OutputFormat": "org.apache.hadoop.hive.ql.io.parquet.MapredParquetOutputFormat",
            "SerdeInfo": {
                "SerializationLibrary":
                    "org.apache.hadoop.hive.ql.io.parquet.serde.ParquetHiveSerDe"
            },
            "Columns": [{"Name": f.name, "Type": glue_type(f.type)} for f in schema],
        },
    }
    if part_col:
        idx = table.schema.get_field_index(part_col)
        table_input["PartitionKeys"] = [
            {"Name": part_col, "Type": glue_type(table.schema.field(idx).type)}
        ]

    try:
        glue.delete_table(DatabaseName=args.database, Name=args.table)
    except glue.exceptions.EntityNotFoundException:
        pass
    glue.create_table(DatabaseName=args.database, TableInput=table_input)
    print(f"   registered {args.database}.{args.table} ({written:,} rows)")


if __name__ == "__main__":
    sys.exit(main())
