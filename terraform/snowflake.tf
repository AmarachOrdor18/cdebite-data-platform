locals {
  schemas = toset(["RAW", "STAGING", "INTERMEDIATE", "MARTS"])

  # The public key without its first and last line, on one line
  public_key = replace(
    replace(file("${path.module}/../secrets/snowflake_key.pub"), "/-----[A-Z ]+-----/", ""),
    "/\\s/", ""
  )
}

# ---------- Compute: smallest size, sleeps after 60 seconds ----------
resource "snowflake_warehouse" "main" {
  name                = "CDEBITE_WH"
  warehouse_size      = "XSMALL"
  auto_suspend        = 60
  auto_resume         = "true"
  initially_suspended = true
}

# ---------- Storage ----------
resource "snowflake_database" "main" {
  name = "CDEBITE"
}

resource "snowflake_schema" "all" {
  for_each = local.schemas
  database = snowflake_database.main.name
  name     = each.key
}

# ---------- Waiting room for files: Python puts lake files here, COPY INTO loads them ----------
resource "snowflake_stage_internal" "lake" {
  name     = "LAKE_STAGE"
  database = snowflake_database.main.name
  schema   = snowflake_schema.all["RAW"].name
}

# ---------- Role and user for the pipeline ----------
resource "snowflake_account_role" "engineer" {
  name = "CDEBITE_ENGINEER"
}

resource "snowflake_service_user" "pipeline" {
  name              = "CDEBITE_SVC"
  rsa_public_key    = local.public_key
  default_role      = snowflake_account_role.engineer.name
  default_warehouse = snowflake_warehouse.main.name
  timezone          = "UTC"
}

resource "snowflake_grant_account_role" "to_pipeline" {
  role_name = snowflake_account_role.engineer.name
  user_name = snowflake_service_user.pipeline.name
}

# Lets you see everything the pipeline builds when you log in yourself
resource "snowflake_grant_account_role" "to_sysadmin" {
  role_name        = snowflake_account_role.engineer.name
  parent_role_name = "SYSADMIN"
}

resource "snowflake_grant_privileges_to_account_role" "warehouse" {
  account_role_name = snowflake_account_role.engineer.name
  privileges        = ["USAGE", "OPERATE"]
  on_account_object {
    object_type = "WAREHOUSE"
    object_name = snowflake_warehouse.main.name
  }
}

resource "snowflake_grant_privileges_to_account_role" "database" {
  account_role_name = snowflake_account_role.engineer.name
  privileges        = ["USAGE", "CREATE SCHEMA"]
  on_account_object {
    object_type = "DATABASE"
    object_name = snowflake_database.main.name
  }
}

resource "snowflake_grant_privileges_to_account_role" "schemas" {
  for_each          = snowflake_schema.all
  account_role_name = snowflake_account_role.engineer.name
  privileges        = ["USAGE", "CREATE TABLE", "CREATE VIEW"]
  on_schema {
    schema_name = each.value.fully_qualified_name
  }
}

resource "snowflake_grant_privileges_to_account_role" "stage" {
  account_role_name = snowflake_account_role.engineer.name
  privileges        = ["READ", "WRITE"]
  on_schema_object {
    object_type = "STAGE"
    object_name = snowflake_stage_internal.lake.fully_qualified_name
  }
}
