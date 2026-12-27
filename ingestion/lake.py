"""Turn rows into raw Parquet files and write them to your S3 data lake."""

import io
import json
import re
from collections.abc import Iterable
from datetime import UTC, date, datetime

import pyarrow as pa
import pyarrow.parquet as pq
from botocore.exceptions import ClientError

from ingestion.config import LAKE_PREFIX, env


def clean_column(name: str) -> str:
    """' Order ID ' -> 'order_id'"""
    name = re.sub(r"(?<=[a-z0-9])(?=[A-Z])", "_", str(name).strip())
    return re.sub(r"[^a-z0-9]+", "_", name.lower()).strip("_") or "unnamed"


def to_text(value) -> str | None:
    """Raw keeps every value as text, so a bad value can never break a load."""
    if value is None or value != value:  # the second check catches NaN
        return None
    if isinstance(value, datetime):
        if value.tzinfo:
            value = value.astimezone(UTC)
        return value.isoformat(sep=" ")
    if isinstance(value, date):
        return value.isoformat()
    if isinstance(value, bool):
        return str(value).lower()
    if isinstance(value, dict | list):
        return json.dumps(value, default=str)
    return str(value)


def build_table(columns: dict[str, Iterable], source: str, source_file: str, run_id: str):
    """Clean the column names, turn values into text and add the load metadata."""
    data = {clean_column(name): [to_text(v) for v in vals] for name, vals in columns.items()}
    rows = len(next(iter(data.values()), []))
    data["_ingested_at"] = [datetime.now(UTC).isoformat(sep=" ")] * rows
    data["_source_system"] = [source] * rows
    data["_source_file"] = [source_file] * rows
    data["_run_id"] = [run_id] * rows
    return pa.table({name: pa.array(vals, pa.string()) for name, vals in data.items()})


def write_parquet(s3, table: pa.Table, key: str, metadata: dict | None = None) -> str:
    """Same key = same file. Running twice overwrites instead of duplicating."""
    buffer = io.BytesIO()
    pq.write_table(table, buffer, compression="snappy")
    full_key = f"{LAKE_PREFIX}/{key}"
    s3.put_object(
        Bucket=env("LAKE_BUCKET"), Key=full_key, Body=buffer.getvalue(), Metadata=metadata or {}
    )
    return full_key


def lake_metadata(s3, key: str) -> dict | None:
    """Metadata of a file already in the lake, or None when it is not there."""
    try:
        return s3.head_object(Bucket=env("LAKE_BUCKET"), Key=f"{LAKE_PREFIX}/{key}")["Metadata"]
    except ClientError as error:
        if error.response["Error"]["Code"] in ("404", "NoSuchKey", "NotFound"):
            return None
        raise
