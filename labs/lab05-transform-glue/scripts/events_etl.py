"""Lab 5 — Glue Spark ETL: aggregate trips by pickup zone.

Reads the raw CSV from the data lake, derives trip duration, aggregates by
zone, and writes Parquet to the curated zone. Bucket is passed as the
--BUCKET job argument so the same script works for every student.
"""
import sys

from awsglue.context import GlueContext
from awsglue.utils import getResolvedOptions
from pyspark.context import SparkContext
from pyspark.sql import functions as F

args = getResolvedOptions(
    sys.argv,
    ["BUCKET", "COL_ID", "COL_START", "COL_END", "COL_QUANTITY",
     "COL_AMOUNT", "COL_CATEGORY", "COL_ZONE"],
)
bucket = args["BUCKET"]
# Each dataset names its columns differently; the job is written against roles.
C_ID, C_START, C_END = args["COL_ID"], args["COL_START"], args["COL_END"]
C_QTY, C_AMT = args["COL_QUANTITY"], args["COL_AMOUNT"]
C_CAT, C_ZONE = args["COL_CATEGORY"], args["COL_ZONE"]

sc = SparkContext()
glue_context = GlueContext(sc)
spark = glue_context.spark_session

src = "s3://{}/raw/events/".format(bucket)
dst = "s3://{}/curated/events_by_zone/".format(bucket)

raw = spark.read.option("header", True).option("inferSchema", True).csv(src)

# The extract is an operational dump, so it arrives with the defects an
# operational system produces. Clean before aggregating: an average computed
# over negative fares, or a zone total that silently includes a NULL group, is
# wrong in a way nobody notices until someone reports the number upstream.
#
#   * duplicate record_id  — a retried export re-sent rows verbatim
#   * NULL zone   — the zone lookup failed for some trips
#   * unparseable time   — a timezone conversion emitted a non-date string
#   * negative fare      — refunds recorded as negative rather than flagged
df = (
    raw.dropDuplicates([C_ID])
       .withColumn("started_ts", F.to_timestamp(C_START))
       .withColumn("ended_ts", F.to_timestamp(C_END))
       .filter(F.col(C_ZONE).isNotNull() & (F.col(C_ZONE) != ""))
       .filter(F.col(C_AMT) >= 0)
       .filter(F.col("started_ts").isNotNull())
       .withColumn(
           "duration_min",
           (F.col("ended_ts").cast("long") - F.col("started_ts").cast("long")) / 60.0,
       )
)

print("rows in: {}  rows after cleaning: {}".format(raw.count(), df.count()))

by_zone = df.groupBy(C_ZONE).agg(
    F.count(F.lit(1)).alias("trips"),
    F.round(F.avg(C_AMT), 2).alias("avg_amount"),
    F.round(F.sum(C_AMT), 2).alias("total_revenue"),
    F.round(F.avg("duration_min"), 1).alias("avg_duration_min"),
)
by_zone.write.mode("overwrite").parquet(dst)

# Second aggregate: revenue + tip behavior by payment type.
by_payment = df.groupBy(C_CAT).agg(
    F.count(F.lit(1)).alias("trips"),
    F.round(F.sum(C_AMT), 2).alias("total_revenue"),
    F.round(F.avg(C_QTY), 2).alias("avg_quantity"),
)
by_payment.write.mode("overwrite").parquet(
    "s3://{}/curated/events_by_category/".format(bucket)
)
