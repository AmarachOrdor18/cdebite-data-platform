"""S3 lake -> Snowflake RAW schema.

1. PUT:  copy each new lake file into a Snowflake stage (a waiting room for files)
2. COPY: load the stage into the table

A file is named after its fingerprint (ETag), and Snowflake remembers which files it has
loaded. So a retry skips finished work, and a changed file is loaded again.
"""

import io
import logging
from pathlib import PurePosixPath

import pyarrow.parquet as pq

from ingestion import clients
from ingestion.config import LAKE_PREFIX, RAW_TABLES, env

log = logging.getLogger(__name__)
STAGE = "@RAW.LAKE_STAGE"


def lake_files(s3, folder: str) -> list[dict]:
    pages = s3.get_paginator("list_objects_v2").paginate(
        Bucket=env("LAKE_BUCKET"), Prefix=f"{LAKE_PREFIX}/{folder}/"
    )
    files = [f for page in pages for f in page.get("Contents", [])]
    if not files:
        raise RuntimeError(f"Nothing in the lake under {folder}. Did the extract step run?")
    return sorted(files, key=lambda f: f["LastModified"])


def read_file(s3, key: str) -> bytes:
    return s3.get_object(Bucket=env("LAKE_BUCKET"), Key=key)["Body"].read()


def put_file(cursor, folder: str, name: str, body: bytes) -> None:
    cursor.execute(
        f"put file://{name} {STAGE}/{folder}/ auto_compress = false", file_stream=io.BytesIO(body)
    )


def stage_name(file: dict) -> str:
    return file["ETag"].strip('"') + PurePosixPath(file["Key"]).suffix


def stage_new_files(cursor, s3, folder: str, files: list[dict]) -> int:
    """Copy only the files that are not in the stage yet."""
    cursor.execute(f"list {STAGE}/{folder}/")
    already_there = {PurePosixPath(row[0]).name for row in cursor.fetchall()}
    new = [f for f in files if stage_name(f) not in already_there]
    for file in new:
        put_file(cursor, folder, stage_name(file), read_file(s3, file["Key"]))
    return len(new)


def create_statement(table: str, columns: list[str]) -> str:
    column_list = ", ".join(f'"{c.upper()}" varchar' for c in columns)
    # schema evolution: a new column in a file is added to the table by itself
    return f"create table if not exists RAW.{table} ({column_list}) enable_schema_evolution = true"


def copy_statement(folder: str, table: str, file_type: str = "parquet") -> str:
    return f"""
        copy into RAW.{table}
        from {STAGE}/{folder}/
        file_format = (type = {file_type})
        match_by_column_name = case_insensitive
        on_error = abort_statement
    """


def loaded_rows(results: list[tuple]) -> int:
    # with no new files Snowflake returns one row holding a message, not file results
    return sum(int(row[3]) for row in results if len(row) > 3)


def load_table(folder: str) -> int:
    table, s3 = RAW_TABLES[folder], clients.lake_s3()
    files = lake_files(s3, folder)
    columns = pq.read_schema(io.BytesIO(read_file(s3, files[-1]["Key"]))).names
    connection = clients.snowflake_connection()
    try:
        cursor = connection.cursor()
        cursor.execute(create_statement(table, columns))
        staged = stage_new_files(cursor, s3, folder, files)
        cursor.execute(copy_statement(folder, table))
        rows = loaded_rows(cursor.fetchall())
        log.info("RAW.%s: %s new files, %s new rows", table, staged, rows)
        return rows
    finally:
        connection.close()
