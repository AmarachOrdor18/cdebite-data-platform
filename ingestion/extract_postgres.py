"""Supabase -> S3 lake. Only new or changed rows are read after the first run."""

import logging
from datetime import UTC, datetime, timedelta

from psycopg2 import sql
from snowflake.connector.errors import ProgrammingError

from ingestion import clients
from ingestion.config import POSTGRES_TABLES
from ingestion.lake import build_table, write_parquet

log = logging.getLogger(__name__)
CHUNK_ROWS = 50_000
OVERLAP = timedelta(days=1)  # re-read one day so late updates are never missed


def find_table(connection, table: str) -> tuple[str, str, dict]:
    """Find the real schema, name and column types, whatever the casing."""
    with connection.cursor() as cursor:
        cursor.execute(
            """
            select table_schema, table_name, column_name, data_type
            from information_schema.columns
            where lower(table_name) = %s
              and table_schema not in ('pg_catalog', 'information_schema', 'auth',
                                       'storage', 'realtime', 'vault', 'extensions')
            order by (table_schema = 'public') desc, table_schema, ordinal_position
            """,
            (table,),
        )
        rows = cursor.fetchall()
    if not rows:
        raise RuntimeError(f"Table {table} was not found in Supabase")
    schema, name = rows[0][0], rows[0][1]
    return schema, name, {r[2]: r[3] for r in rows if (r[0], r[1]) == (schema, name)}


def last_loaded(table: str, cursor_column: str) -> datetime | None:
    """Newest change already in Snowflake. None means load everything."""
    query = f"""
        select max(try_to_timestamp_tz({cursor_column})) from RAW.{table}
        where try_to_timestamp_tz({cursor_column}) <= current_timestamp()
    """
    connection = clients.snowflake_connection()
    try:
        return connection.cursor().execute(query).fetchone()[0]
    except ProgrammingError as error:
        if error.errno == 2003:  # the table does not exist yet: first run
            return None
        raise
    finally:
        connection.close()


def extract_table(table: str, run_id: str) -> int:
    cursor_column = POSTGRES_TABLES[table]["cursor"]
    connection = clients.postgres()
    try:
        schema, name, types = find_table(connection, table)
        query = sql.SQL("select * from {}.{}").format(sql.Identifier(schema), sql.Identifier(name))
        params: tuple = ()
        since = None
        if types.get(cursor_column, "").startswith("timestamp"):
            since = last_loaded(table, cursor_column)
        if since:
            since = since.astimezone(UTC) - OVERLAP
            query += sql.SQL(" where {} >= %s").format(sql.Identifier(cursor_column))
            params = (since,)
        log.info("%s: reading %s", table, f"changes since {since}" if since else "everything")

        s3 = clients.lake_s3()
        folder = f"supabase/{table}/load_date={datetime.now(UTC):%Y-%m-%d}/run={run_id}"
        total = part = 0
        with connection.cursor(name=f"extract_{table}") as cursor:  # streams, saves memory
            cursor.itersize = CHUNK_ROWS
            cursor.execute(query, params)
            while rows := cursor.fetchmany(CHUNK_ROWS):
                names = [column.name for column in cursor.description]
                columns = dict(zip(names, zip(*rows, strict=True), strict=True))
                data = build_table(columns, "supabase", f"{schema}.{name}", run_id)
                write_parquet(s3, data, f"{folder}/part-{part:04d}.parquet")
                total += len(rows)
                part += 1
        log.info("%s: wrote %s rows in %s files", table, total, part)
        return total
    finally:
        connection.close()
