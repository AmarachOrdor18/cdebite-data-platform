"""All settings in one place. Values come from the .env file, never from code."""

import os

LAKE_PREFIX = "raw"

# Supabase tables: primary key, and the column that tells us a row is new or changed
POSTGRES_TABLES = {
    "users": {"pk": "user_id", "cursor": "updated_at"},
    "restaurants": {"pk": "restaurant_id", "cursor": "updated_at"},
    "orders": {"pk": "order_id", "cursor": "updated_at"},
    "order_items": {"pk": "order_item_id", "cursor": "created_at"},
    "payments": {"pk": "payment_id", "cursor": "updated_at"},
    "couriers": {"pk": "courier_id", "cursor": "created_at"},
}

# Event streams in the source S3 bucket
S3_ENTITIES = ["app_events", "driver_gps_pings"]

# Google Sheets: raw table name -> .env variable that holds the sheet ID
SHEETS = {
    "courier_shifts": "SHEET_ID_COURIER_SHIFTS",
    "marketing_promos": "SHEET_ID_MARKETING_PROMOS",
    "commission_contracts": "SHEET_ID_COMMISSION_CONTRACTS",
    "support_refunds": "SHEET_ID_SUPPORT_REFUNDS",
}

# Folder in the lake -> table in the Snowflake RAW schema
RAW_TABLES = (
    {f"supabase/{t}": t for t in POSTGRES_TABLES}
    | {f"s3_events/{e}": e for e in S3_ENTITIES}
    | {f"google_sheets/{s}": s for s in SHEETS}
)


def env(name: str) -> str:
    value = os.environ.get(name, "").strip()
    if not value:
        raise RuntimeError(f"{name} is empty. Fill it in your .env file, then restart Docker.")
    return value
