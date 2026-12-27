"""Connections to every system. Nothing secret is printed or stored here."""

import json
import os
from urllib.parse import unquote, urlparse

import boto3
import psycopg2
import snowflake.connector

from ingestion.config import env


def source_aws(service: str):
    """Where the source files and the database login are (read from here)."""
    return boto3.client(
        service,
        aws_access_key_id=env("SOURCE_AWS_ACCESS_KEY_ID"),
        aws_secret_access_key=env("SOURCE_AWS_SECRET_ACCESS_KEY"),
        region_name=os.environ.get("SOURCE_AWS_REGION", "eu-north-1"),
    )


def lake_s3():
    """The data lake (write to here)."""
    return boto3.client(
        "s3",
        aws_access_key_id=env("LAKE_AWS_ACCESS_KEY_ID"),
        aws_secret_access_key=env("LAKE_AWS_SECRET_ACCESS_KEY"),
        region_name=os.environ.get("LAKE_AWS_REGION", "eu-north-1"),
    )


def parse_db_secret(text: str) -> dict:
    """Accept the secret as JSON, as a postgres:// URL, or as KEY=VALUE lines."""
    text = text.strip()
    if text.startswith(("postgres://", "postgresql://")):
        url = urlparse(text)
        return {
            "host": url.hostname,
            "port": url.port or 5432,
            "dbname": url.path.lstrip("/") or "postgres",
            "user": unquote(url.username or ""),
            "password": unquote(url.password or ""),
        }
    if text.startswith("{"):
        raw = json.loads(text)
    else:
        lines = [line for line in text.splitlines() if "=" in line]
        raw = {k.strip(): v.strip().strip("\"'") for k, v in (x.split("=", 1) for x in lines)}
    raw = {k.lower(): v for k, v in raw.items()}

    for key in ("url", "database_url", "connection_string", "uri"):
        if str(raw.get(key, "")).startswith("postgres"):
            return parse_db_secret(raw[key])

    def pick(*names, default=None):
        for name in names:
            for key, value in raw.items():
                if key == name or key.endswith("_" + name):
                    return value
        if default is None:
            raise KeyError(f"No {names[0]} in the database secret. Keys found: {sorted(raw)}")
        return default

    return {
        "host": pick("host", "hostname", "server"),
        "port": int(pick("port", default=5432)),
        "dbname": pick("dbname", "database", "db", "name", default="postgres"),
        "user": pick("user", "username"),
        "password": pick("password", "pass"),
    }


def postgres():
    parameter = source_aws("ssm").get_parameter(
        Name=env("SUPABASE_SSM_PARAMETER"), WithDecryption=True
    )
    secret = parse_db_secret(parameter["Parameter"]["Value"])
    connection = psycopg2.connect(**secret, sslmode="require", connect_timeout=30)
    connection.set_session(readonly=True)
    return connection


def snowflake_connection():
    return snowflake.connector.connect(
        account=env("SNOWFLAKE_ACCOUNT"),
        user=env("SNOWFLAKE_USER"),
        private_key_file=env("SNOWFLAKE_PRIVATE_KEY_PATH"),
        role=env("SNOWFLAKE_ROLE"),
        warehouse=env("SNOWFLAKE_WAREHOUSE"),
        database=env("SNOWFLAKE_DATABASE"),
        schema="RAW",
    )
