"""Private Google Sheets -> S3 lake."""

import hashlib
import json
import logging

import gspread

from ingestion import clients
from ingestion.config import SHEETS, env
from ingestion.lake import build_table, lake_metadata, write_parquet

log = logging.getLogger(__name__)


def rows_to_columns(values: list[list[str]]) -> dict[str, list]:
    """First row is the header. Drop blank rows and columns with no header."""
    header, *body = values
    body = [row for row in body if any(cell.strip() for cell in row)]
    return {
        name: [row[i] if i < len(row) and row[i].strip() else None for row in body]
        for i, name in enumerate(header)
        if name.strip()
    }


def extract_sheet(entity: str, run_id: str) -> int:
    google = gspread.service_account(filename=env("GOOGLE_APPLICATION_CREDENTIALS"))
    values = google.open_by_key(env(SHEETS[entity])).get_worksheet(0).get_all_values()
    columns = rows_to_columns(values)

    # The file is named after its content, so an unchanged sheet is not written again
    fingerprint = hashlib.sha256(json.dumps(values).encode()).hexdigest()[:16]
    key = f"google_sheets/{entity}/{fingerprint}.parquet"
    s3 = clients.lake_s3()
    if lake_metadata(s3, key) is not None:
        log.info("%s: no change since the last run", entity)
        return 0
    table = build_table(columns, "google_sheets", entity, run_id)
    write_parquet(s3, table, key)
    log.info("%s: wrote %s rows", entity, table.num_rows)
    return table.num_rows
