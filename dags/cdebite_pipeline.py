"""CDEBite daily pipeline: extract -> load -> transform -> test."""

import os
import re
from datetime import datetime, timedelta

from airflow.providers.standard.operators.bash import BashOperator
from airflow.sdk import dag, get_current_context, task, task_group
from alerts import notify_failure

from ingestion.config import POSTGRES_TABLES, RAW_TABLES, S3_ENTITIES, SHEETS

DBT_DIR = os.environ.get("DBT_PROJECT_DIR", "/opt/airflow/dbt/cdebite")
DBT = f"cd {DBT_DIR} && /opt/airflow/dbt_venv/bin/dbt"


def run_slug() -> str:
    """One stable name per DAG run. A retry gets the same name, so it overwrites its own files."""
    return re.sub(r"[^A-Za-z0-9]+", "-", get_current_context()["run_id"]).strip("-")


@dag(
    dag_id="cdebite_pipeline",
    schedule="0 5 * * *",
    start_date=datetime(2026, 12, 1),
    catchup=False,
    max_active_runs=1,
    default_args={
        "owner": "data-engineering",
        "retries": 3,
        "retry_delay": timedelta(minutes=1),
        "retry_exponential_backoff": True,
        "max_retry_delay": timedelta(minutes=10),
        "execution_timeout": timedelta(hours=1),
        "on_failure_callback": notify_failure,
    },
    tags=["cdebite"],
    doc_md=__doc__,
)
def cdebite_pipeline():
    @task_group
    def extract():
        @task(max_active_tis_per_dag=3)
        def supabase(table: str) -> int:
            from ingestion.extract_postgres import extract_table

            return extract_table(table, run_slug())

        @task
        def s3_events(entity: str) -> int:
            from ingestion.extract_s3 import extract_entity

            return extract_entity(entity, run_slug())

        @task
        def google_sheets(entity: str) -> int:
            from ingestion.extract_sheets import extract_sheet

            return extract_sheet(entity, run_slug())

        supabase.expand(table=list(POSTGRES_TABLES))
        s3_events.expand(entity=S3_ENTITIES)
        google_sheets.expand(entity=list(SHEETS))

    @task(max_active_tis_per_dag=4)
    def load_raw(folder: str) -> int:
        from ingestion.load_snowflake import load_table

        return load_table(folder)

    # "dbt build" runs each model and then its tests. A failed test stops what comes after it.
    # "cautious" = only run a test when every table it needs is part of this step.
    dbt_staging = BashOperator(
        task_id="dbt_clean_and_test_staging",
        bash_command=f"{DBT} build --select funnel_event_map staging --indirect-selection cautious",
        retries=1,
    )
    dbt_marts = BashOperator(
        task_id="dbt_model_and_test_marts",
        bash_command=f"{DBT} build --select intermediate marts",
        retries=1,
    )

    extract() >> load_raw.expand(folder=list(RAW_TABLES)) >> dbt_staging >> dbt_marts


cdebite_pipeline()
