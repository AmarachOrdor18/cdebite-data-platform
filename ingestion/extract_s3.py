"""Source S3 bucket -> S3 lake. Each source file is copied once.

We compare file fingerprints (ETags), not dates. So a file that lands late in an
old day's folder is still picked up, and an unchanged file is never copied twice.
"""

import io
import logging
import re
from concurrent.futures import ThreadPoolExecutor

import pyarrow as pa
import pyarrow.parquet as pq

from ingestion import clients
from ingestion.config import env
from ingestion.lake import build_table, lake_metadata, write_parquet

log = logging.getLogger(__name__)


def list_source_files(source, entity: str) -> list[dict]:
    pages = source.get_paginator("list_objects_v2").paginate(Bucket=env("SOURCE_BUCKET"))
    return [
        item
        for page in pages
        for item in page.get("Contents", [])
        if entity in item["Key"].lower() and item["Key"].lower().endswith(".parquet")
    ]


def read_columns(body: bytes, key: str) -> dict[str, list]:
    table = pq.ParquetFile(io.BytesIO(body)).read()
    columns = {}
    for field in table.schema:
        column = table[field.name]
        if pa.types.is_timestamp(field.type):  # Python dates stop at microseconds
            column = column.cast(pa.timestamp("us", tz=field.type.tz), safe=False)
        columns[field.name] = column.to_pylist()
    # year=2026/month=10/day=01 may exist only in the folder name, so add it back
    for name, value in re.findall(r"(\w+)=([^/]+)/", key):
        columns.setdefault(name, [value] * table.num_rows)
    return columns


def copy_file(source, lake, entity: str, item: dict, run_id: str) -> int:
    target = f"s3_events/{entity}/{item['Key']}"
    etag = item["ETag"].strip('"')
    existing = lake_metadata(lake, target)
    if existing and existing.get("source-etag") == etag:
        return 0
    body = source.get_object(Bucket=env("SOURCE_BUCKET"), Key=item["Key"])["Body"].read()
    table = build_table(read_columns(body, item["Key"]), "aws_s3", item["Key"], run_id)
    write_parquet(lake, table, target, {"source-etag": etag})
    return table.num_rows


def extract_entity(entity: str, run_id: str) -> int:
    source, lake = clients.source_aws("s3"), clients.lake_s3()
    files = list_source_files(source, entity)
    if not files:
        raise RuntimeError(f"No {entity} parquet files found in {env('SOURCE_BUCKET')}")
    with ThreadPoolExecutor(max_workers=4) as pool:
        rows = list(pool.map(lambda f: copy_file(source, lake, entity, f, run_id), files))
    log.info(
        "%s: %s files found, %s new, %s rows", entity, len(files), sum(map(bool, rows)), sum(rows)
    )
    return sum(rows)
