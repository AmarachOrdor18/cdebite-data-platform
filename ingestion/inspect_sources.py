"""Look at every source before building. Run: python -m ingestion.inspect_sources"""

import gspread
from psycopg2 import sql

from ingestion import clients
from ingestion.config import POSTGRES_TABLES, S3_ENTITIES, SHEETS, env
from ingestion.extract_postgres import find_table
from ingestion.extract_s3 import list_source_files, read_columns

SHOW_VALUES = {
    "users": ["city", "account_status"],
    "restaurants": ["city", "cuisine_type"],
    "orders": ["order_status", "promo_code"],
    "payments": ["payment_status", "payment_method", "currency"],
    "couriers": ["city", "vehicle_type"],
}


def show_postgres():
    print("\n===== SUPABASE =====")
    connection = clients.postgres()
    with connection.cursor() as cursor:
        for table in POSTGRES_TABLES:
            schema, name, types = find_table(connection, table)
            target = sql.SQL("{}.{}").format(sql.Identifier(schema), sql.Identifier(name))
            cursor.execute(sql.SQL("select count(*) from {}").format(target))
            print(f"\n{schema}.{name}: {cursor.fetchone()[0]:,} rows")
            print("  columns:", ", ".join(f"{c} ({t})" for c, t in types.items()))
            for column in SHOW_VALUES.get(table, []):
                if column in types:
                    cursor.execute(
                        sql.SQL(
                            "select {0}, count(*) from {1} group by 1 order by 2 desc limit 15"
                        ).format(sql.Identifier(column), target)
                    )
                    print(f"  {column}:", cursor.fetchall())
    connection.close()


def show_s3():
    print("\n===== S3 =====")
    source = clients.source_aws("s3")
    for entity in S3_ENTITIES:
        files = list_source_files(source, entity)
        size = sum(f["Size"] for f in files) / 1e6
        print(f"\n{entity}: {len(files)} files, {size:,.1f} MB")
        if not files:
            continue
        print("  first:", files[0]["Key"], "\n  last: ", files[-1]["Key"])
        body = source.get_object(Bucket=env("SOURCE_BUCKET"), Key=files[0]["Key"])["Body"].read()
        columns = read_columns(body, files[0]["Key"])
        print("  sample row:", {name: values[0] for name, values in columns.items() if values})
        if "event_name" in columns:
            print("  event_name:", sorted({str(v) for v in columns["event_name"]}))


def show_sheets():
    print("\n===== GOOGLE SHEETS =====")
    google = gspread.service_account(filename=env("GOOGLE_APPLICATION_CREDENTIALS"))
    for entity, variable in SHEETS.items():
        values = google.open_by_key(env(variable)).get_worksheet(0).get_all_values()
        print(f"\n{entity}: {len(values) - 1} rows\n  {values[0]}\n  {values[1]}")


if __name__ == "__main__":
    for step in (show_sheets, show_s3, show_postgres):
        try:
            step()
        except Exception as error:
            print(f"\n!!! {step.__name__} failed: {type(error).__name__}: {error}")
