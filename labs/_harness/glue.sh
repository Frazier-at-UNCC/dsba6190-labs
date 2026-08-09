#!/usr/bin/env bash
# DSBA 6910 — Glue Data Catalog helpers.
#
# Athena's DDL (CREATE DATABASE / CREATE EXTERNAL TABLE) is a thin front-end over
# the Glue Data Catalog. These helpers call the Glue API directly instead, which
# is what Athena does under the hood and works identically against real AWS.
#
# Registering a table is a *catalog* operation, not a data operation: it records
# where the files live and how to read them. Nothing is copied or rewritten.

# glue_database <db>
# Create a Glue database if it does not already exist.
glue_database() {
  local db="$1"
  aws glue get-database --name "$db" >/dev/null 2>&1 && return 0
  aws glue create-database --database-input "{\"Name\":\"${db}\"}" >/dev/null
}

# glue_register_table <db> <table> <s3-location> <format> <columns> [partition-keys]
#
#   format      one of: csv | parquet | json   (must match the files' extension)
#   columns     "name:type,name:type,..."      e.g. "record_id:string,fare:double"
#   partitions  same syntax; omit if unpartitioned
#
# Replaces the table if it already exists, so solutions are re-runnable.
glue_register_table() {
  local db="$1" table="$2" location="$3" fmt="$4" cols="$5" parts="${6:-}"

  local table_input
  table_input=$(FMT="$fmt" COLS="$cols" PARTS="$parts" LOC="$location" TBL="$table" python3 - <<'PY'
import json, os

fmt = os.environ["FMT"]
# Athena/Hive metadata for each format. MiniStack keys off `classification`;
# real AWS Athena keys off InputFormat + SerDe. Set both so the same call works
# against either backend.
SHAPES = {
    "parquet": (
        "org.apache.hadoop.hive.ql.io.parquet.MapredParquetInputFormat",
        "org.apache.hadoop.hive.ql.io.parquet.MapredParquetOutputFormat",
        "org.apache.hadoop.hive.ql.io.parquet.serde.ParquetHiveSerDe",
    ),
    "csv": (
        "org.apache.hadoop.mapred.TextInputFormat",
        "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat",
        "org.apache.hadoop.hive.serde2.lazy.LazySimpleSerDe",
    ),
    "json": (
        "org.apache.hadoop.mapred.TextInputFormat",
        "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat",
        "org.openx.data.jsonserde.JsonSerDe",
    ),
}
if fmt not in SHAPES:
    raise SystemExit(f"glue_register_table: unknown format '{fmt}'")
in_fmt, out_fmt, serde = SHAPES[fmt]

def parse(spec):
    out = []
    for pair in (p.strip() for p in spec.split(",")):
        if not pair:
            continue
        name, _, typ = pair.partition(":")
        out.append({"Name": name.strip(), "Type": (typ.strip() or "string")})
    return out

serde_params = {"serialization.format": "1"}
if fmt == "csv":
    # The sample files carry a header row; Athena must not read it as data.
    serde_params["skip.header.line.count"] = "1"
    serde_params["field.delim"] = ","

table_input = {
    "Name": os.environ["TBL"],
    "TableType": "EXTERNAL_TABLE",
    # `classification` is what MiniStack's Athena reads to pick a DuckDB reader,
    # and what a real Glue crawler would stamp on the table.
    "Parameters": {"classification": fmt, "EXTERNAL": "TRUE"},
    "StorageDescriptor": {
        "Location": os.environ["LOC"],
        "InputFormat": in_fmt,
        "OutputFormat": out_fmt,
        "Compressed": False,
        "SerdeInfo": {"SerializationLibrary": serde, "Parameters": serde_params},
        "Columns": parse(os.environ["COLS"]),
    },
}
parts = os.environ.get("PARTS", "")
if parts:
    table_input["PartitionKeys"] = parse(parts)

print(json.dumps(table_input))
PY
  ) || return 1

  aws glue delete-table --database-name "$db" --name "$table" >/dev/null 2>&1
  aws glue create-table --database-name "$db" --table-input "$table_input" >/dev/null
}

# bulk_convert <db> <table> <source-s3> <target-s3> [partition-column] [columns]
#
# Rewrite a whole raw dataset as columnar Parquet and catalogue it. Use this for
# format conversion, where nothing is aggregated; use athena_ctas for query
# results that reduce. See _harness/convert.py for why the two are separate.
bulk_convert() {
  local db="$1" table="$2" source="$3" target="$4" part="${5:-}" cols="${6:-}"
  local args=(--source "$source" --target "$target" --database "$db" --table "$table")
  [ -n "$part" ] && args+=(--partition-by "$part")
  [ -n "$cols" ] && args+=(--columns "$cols")
  python3 "${_HARNESS_DIR}/convert.py" "${args[@]}"
}

# athena_ctas <db> <table> <s3-location> <sql> [partition-column]
#
# The hand-built equivalent of Athena's CREATE TABLE ... AS SELECT: run the
# query, write the result to S3 as Parquet, register it in the Glue catalog.
# See _harness/materialize.py for why the three steps are kept separate.
athena_ctas() {
  local db="$1" table="$2" location="$3" sql="$4" part="${5:-}"
  local args=(--database "$db" --table "$table" --location "$location" --sql "$sql")
  [ -n "$part" ] && args+=(--partition-by "$part")
  python3 "${_HARNESS_DIR}/materialize.py" "${args[@]}"
}
