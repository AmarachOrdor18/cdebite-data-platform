from datetime import UTC, datetime
from decimal import Decimal

from ingestion.clients import parse_db_secret
from ingestion.extract_sheets import rows_to_columns
from ingestion.lake import build_table, clean_column, to_text
from ingestion.load_snowflake import copy_statement, create_statement, stage_name


def test_column_names_become_snake_case():
    assert clean_column("  Order ID ") == "order_id"
    assert clean_column("courierStatus") == "courier_status"
    assert clean_column("commission_%") == "commission"


def test_values_become_text_and_empty_values_stay_empty():
    assert to_text(None) is None
    assert to_text(float("nan")) is None
    assert to_text(Decimal("12.50")) == "12.50"
    assert to_text({"a": 1}) == '{"a": 1}'
    assert to_text(datetime(2026, 10, 1, 9, tzinfo=UTC)) == "2026-10-01 09:00:00+00:00"


def test_load_metadata_is_added():
    table = build_table({"Order ID": [1, 2]}, "supabase", "public.orders", "run-1")
    assert table["order_id"].to_pylist() == ["1", "2"]
    assert table["_run_id"].to_pylist() == ["run-1", "run-1"]
    assert "_ingested_at" in table.column_names


def test_blank_sheet_rows_and_columns_are_dropped():
    rows = [["ticket_id", ""], ["TKT-1", ""], ["", ""]]
    assert rows_to_columns(rows) == {"ticket_id": ["TKT-1"]}


def test_database_secret_is_read_in_every_format():
    expected = {"host": "h", "port": 6543, "dbname": "postgres", "user": "u", "password": "p@1"}
    assert parse_db_secret("postgresql://u:p%401@h:6543/postgres") == expected
    as_json = '{"host":"h","port":"6543","database":"postgres","username":"u","password":"p@1"}'
    assert parse_db_secret(as_json) == expected
    assert parse_db_secret("DB_HOST=h\nDB_PORT=6543\nDB_USER=u\nDB_PASSWORD='p@1'") == expected


def test_load_uses_the_right_table_and_folder():
    assert '"ORDER_ID" varchar' in create_statement("orders", ["order_id"])
    assert "RAW.orders" in copy_statement("supabase/orders", "orders")
    assert "@RAW.LAKE_STAGE/supabase/orders/" in copy_statement("supabase/orders", "orders")


def test_a_changed_file_gets_a_new_name_in_the_stage():
    before = stage_name({"Key": "raw/a/part-0.parquet", "ETag": '"abc"'})
    after = stage_name({"Key": "raw/a/part-0.parquet", "ETag": '"def"'})
    assert before == "abc.parquet"
    assert before != after
