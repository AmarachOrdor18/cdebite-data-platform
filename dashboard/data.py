"""Reads the MARTS tables from Snowflake. No business rules here: dbt already did that work."""

import os
from decimal import Decimal
from pathlib import Path

import pandas as pd
import snowflake.connector
import streamlit as st
from cryptography.hazmat.primitives.serialization import load_pem_private_key

TABLES = {
    "profit": "MART_ORDER_PROFITABILITY",
    "delivery": "MART_DELIVERY_PERFORMANCE",
    "coverage": "MART_SHIFT_COVERAGE",
    "promos": "MART_PROMO_PERFORMANCE",
    "funnel": "MART_FUNNEL_DAILY",
    "checks": "MART_PAYMENT_RECONCILIATION",
}


def read_key():
    # Docker on Windows shows shared files as open to everyone, and Snowflake refuses
    # to open such a key file. So we read the key ourselves and hand it over.
    return load_pem_private_key(Path(os.environ["SNOWFLAKE_PRIVATE_KEY_PATH"]).read_bytes(), None)


def connect():
    return snowflake.connector.connect(
        account=os.environ["SNOWFLAKE_ACCOUNT"],
        user=os.environ["SNOWFLAKE_USER"],
        private_key=read_key(),
        role=os.environ["SNOWFLAKE_ROLE"],
        warehouse=os.environ["SNOWFLAKE_WAREHOUSE"],
        database=os.environ["SNOWFLAKE_DATABASE"],
        client_session_keep_alive=True,
    )


def run_query(connection, query: str) -> pd.DataFrame:
    cursor = connection.cursor()
    cursor.execute(query)
    names = [column[0].lower() for column in cursor.description]
    rows = [[float(v) if isinstance(v, Decimal) else v for v in row] for row in cursor.fetchall()]
    return pd.DataFrame(rows, columns=names)


@st.cache_data(ttl=3600, show_spinner="Reading Snowflake...")
def load_all() -> dict[str, pd.DataFrame]:
    connection = connect()
    try:
        return {
            name: run_query(connection, f"select * from MARTS.{t}") for name, t in TABLES.items()
        }
    finally:
        connection.close()
