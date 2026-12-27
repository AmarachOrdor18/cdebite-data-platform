FROM apache/airflow:3.1.5-python3.12

ARG CONSTRAINTS=https://raw.githubusercontent.com/apache/airflow/constraints-3.1.5/constraints-3.12.txt

COPY requirements.txt /requirements.txt
RUN pip install --no-cache-dir -r /requirements.txt --constraint "${CONSTRAINTS}"

# dbt lives in its own virtual environment so its packages never clash with Airflow's
RUN python -m venv /opt/airflow/dbt_venv \
    && PIP_USER=false /opt/airflow/dbt_venv/bin/pip install --no-cache-dir \
       dbt-core==1.12.8 dbt-snowflake==1.12.6

ENV PYTHONPATH=/opt/airflow \
    DBT_PROJECT_DIR=/opt/airflow/dbt/cdebite \
    DBT_PROFILES_DIR=/opt/airflow/dbt/cdebite \
    DBT_TARGET_PATH=/tmp/dbt/target \
    DBT_LOG_PATH=/tmp/dbt/logs \
    PATH="${PATH}:/opt/airflow/dbt_venv/bin"

COPY --chown=airflow:root ingestion /opt/airflow/ingestion
COPY --chown=airflow:root dags /opt/airflow/dags
COPY --chown=airflow:root dbt /opt/airflow/dbt
COPY --chown=airflow:root tests /opt/airflow/tests
COPY --chown=airflow:root pyproject.toml /opt/airflow/pyproject.toml
