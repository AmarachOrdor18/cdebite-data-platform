# CDEBite Unified Data Platform

CDEBite is a food delivery platform in Lisbon, Porto, Braga and Coimbra. Its data sat in three places that did not talk to each other: a Supabase database, event files in S3 and four Google Sheets. This project brings all twelve datasets into one warehouse and answers four questions for management.

| Question | Table in `MARTS` |
| --- | --- |
| Which orders make money? | `mart_order_profitability` |
| Why are deliveries late or cancelled? | `mart_delivery_performance`, `mart_shift_coverage` |
| Which promo codes bring people back, and where do users drop off? | `mart_promo_performance`, `mart_funnel_daily` |
| Where do the systems disagree? | `mart_payment_reconciliation` |

## Architecture

![AWS architecture](docs/cdebite_aws_architecture.png)

Terraform creates the AWS and Snowflake resources. GitHub Actions checks the code and pushes the Docker image to Docker Hub.

## Tools and why

| Tool | Why |
| --- | --- |
| Amazon S3 | Cheap raw storage that keeps every file exactly as it arrived |
| Snowflake | Loads Parquet with `COPY INTO` and remembers which files it has loaded |
| dbt | Models, tests and documentation in SQL, all in Git |
| Airflow | Order of steps, retries, schedule and failure alerts |
| Docker | The same environment on every computer |
| Terraform | Infrastructure that can be reviewed and rebuilt |
| Streamlit | The dashboard for management, written in Python and kept in Git |
| GitHub Actions | Checks every push, then builds and pushes the images |

## Project structure

```
ingestion/     Python that extracts each source and loads Snowflake
dags/          Airflow DAG and the failure alert
dbt/cdebite/   staging, intermediate and marts models, with tests
terraform/     S3, IAM and Snowflake resources
dashboard/     Streamlit dashboard for management
docs/          diagrams
tests/         unit tests for the Python code
.github/       CI (lint, test, validate) and CD (build and push image)
```

## Data model

![Entity relationship diagram](docs/cdebite_erd.png)

Star schema. `fct_orders` has one row per order and joins to `dim_customer`, `dim_restaurant`, `dim_restaurant_contract`, `dim_courier`, `dim_promo` and `dim_date`. Other facts: `fct_order_items`, `fct_courier_shifts`, `fct_app_events`.

**Net contribution margin** = commission + delivery fee - discount - approved refunds - share of shift pay - peak bonus.

## How the pipeline stays reliable

- **Idempotent:** a retry writes to the same file name, Snowflake skips files it has loaded, and staging keeps one row per ID.
- **Incremental:** the database is read from the last `updated_at`, with a one-day overlap. S3 files are compared by fingerprint, so late files are picked up.
- **Retries:** extract and load tasks retry three times with growing waits.
- **Alerts:** a task that still fails sends a Slack message.
- **Tests:** dbt tests run after each layer. A failed test stops the layers after it.
- **Late refunds and contract changes:** `fct_orders` is rebuilt each run, so old margins stay right.

## Dashboard

The end product. It has four tabs, one for each question above, with filters for dates and cities. Start it with `docker compose up -d --build dashboard` and open http://localhost:8501.

## Data problems found and handled

| Problem | Fix |
| --- | --- |
| Refund order IDs such as `#C2C37A5D-...` | Remove `#`, lower case, then join |
| Promo codes in mixed case (`save20`) | Upper case on both sides |
| Times without a leading zero (`4:36`) and mixed date styles | One `clean_timestamp` macro |
| Emails with spaces, capitals or a wrong shape | Cleaned. Invalid ones become empty and are flagged |
| Repeated payments and GPS pings | Counted once |
| The app events only hold sessions that ended in an order | They cannot show where people leave the app. The dashboard says so and shows what happens after the order |
| Commission rates that change over time | Each order uses the rate valid on its own date |

## Source access

The bootcamp account gives students S3 and SSM access in the browser, but no access key. So I downloaded the `app_events` and `driver_gps_pings` files once and uploaded them, unchanged, to a source bucket in my own AWS account. The Supabase login is in my own Parameter Store. The pipeline then extracts from S3, Parameter Store and Supabase in the normal way. To use the original bucket, change the `SOURCE_` values in `.env`.

## Security

- My AWS account blocks every outside account from its buckets. So Snowflake never reads S3. Python copies the files from S3 to a Snowflake stage, and `COPY INTO` loads them.
- The pipeline has its own AWS user. It can read the source bucket and one parameter, and it can read and write `raw/` in the lake. It can do nothing else.
- Terraform and Python log in to Snowflake with a key pair, not a password.

## Assumptions

- All times are read as UTC.
- CDEBite pays for discounts and keeps the delivery fee.
- An order is late after 45 minutes. Peak hours are 12:00 to 13:59 and 19:00 to 21:59.
- Card processing fees and restaurant onboarding fees are not in the margin.

The limits are variables in `dbt/cdebite/dbt_project.yml`.

## Set up

You need Docker, Terraform, the AWS CLI, an AWS account and a Snowflake account.

1. Copy `.env.example` to `.env` and fill it in.
2. Put `google_service_account.json`, `snowflake_key.p8` and `snowflake_key.pub` in `secrets/`.
3. Copy `terraform/terraform.tfvars.example` to `terraform/terraform.tfvars` and fill it in.
4. Create the infrastructure:
   ```bash
   cd terraform
   terraform init -backend-config="bucket=YOUR_STATE_BUCKET"
   terraform apply
   ```
5. Start Airflow with `docker compose up -d --build` and open http://localhost:8080.
6. Turn on `cdebite_pipeline` and trigger it.
7. Start the dashboard with `docker compose up -d --build dashboard` and open http://localhost:8501.

Secrets are never committed. `.env`, `secrets/` and `*.tfvars` are in `.gitignore`.
