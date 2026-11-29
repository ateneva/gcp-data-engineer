terraform {
  required_providers {
    postgresql = {
      source  = "cyrilgdn/postgresql"
      version = ">= 1.19.0, < 2.0.0"
    }
  }
}

locals {
  postgresql_setup_stream_configs = {
    for file in fileset(path.module, "streams/*.yaml") :
    trimsuffix(basename(file), ".yaml") => yamldecode(file("${path.module}/${file}"))
  }

  postgresql_connection_config = yamldecode(
    file("${path.module}/connections/dvdrental.yaml")
  )
}

data "google_secret_manager_secret_version" "postgresql_setup_credentials" {
  secret  = "projects/data-geeking-gcp/secrets/${local.postgresql_connection_config.credentials_secret_id}"
  version = "latest"
}

locals {
  postgresql_setup_credentials = jsondecode(
    data.google_secret_manager_secret_version.postgresql_setup_credentials.secret_data
  )
}

provider "postgresql" {
  host      = local.postgresql_setup_credentials.host
  port      = 5432
  database  = local.postgresql_setup_credentials.database
  username  = local.postgresql_setup_credentials.username
  password  = local.postgresql_setup_credentials.password
  sslmode   = "require"
  superuser = false
}

provider "postgresql" {
  alias     = "datastream"
  host      = local.postgresql_setup_credentials.host
  port      = 5432
  database  = local.postgresql_setup_credentials.database
  username  = local.postgresql_setup_credentials.datastream_username
  password  = local.postgresql_setup_credentials.datastream_password
  sslmode   = "require"
  superuser = false
}

// Import the Datastream role created in the PostgreSQL source database.
import {
  to = postgresql_role.datastream_user
  id = local.postgresql_setup_credentials.datastream_username
}

resource "postgresql_role" "datastream_user" {
  name           = local.postgresql_setup_credentials.datastream_username
  login          = true
  password       = local.postgresql_setup_credentials.datastream_password
  replication    = true
  roles          = ["cloudsqlsuperuser"]
  skip_drop_role = true
}

resource "postgresql_grant" "datastream_schema_usage" {
  database    = local.postgresql_setup_credentials.database
  role        = postgresql_role.datastream_user.name
  schema      = "public"
  object_type = "schema"
  privileges  = ["USAGE"]
}

resource "postgresql_grant" "datastream_table_select" {
  database    = local.postgresql_setup_credentials.database
  role        = postgresql_role.datastream_user.name
  schema      = "public"
  object_type = "table"
  privileges  = ["SELECT"]
}

resource "postgresql_default_privileges" "datastream_future_table_select" {
  database    = local.postgresql_setup_credentials.database
  owner       = local.postgresql_setup_credentials.username
  role        = postgresql_role.datastream_user.name
  schema      = "public"
  object_type = "table"
  privileges  = ["SELECT"]
}

resource "postgresql_publication" "dvdrental" {
  for_each   = local.postgresql_setup_stream_configs
  name       = each.value.source.publication
  database   = local.postgresql_setup_credentials.database
  all_tables = true

  depends_on = [
    postgresql_role.datastream_user,
    postgresql_grant.datastream_schema_usage,
    postgresql_grant.datastream_table_select,
  ]
}

resource "postgresql_replication_slot" "dvdrental" {
  provider = postgresql.datastream

  for_each = local.postgresql_setup_stream_configs
  name     = each.value.source.replication_slot
  database = local.postgresql_setup_credentials.database
  plugin   = "pgoutput"

  depends_on = [postgresql_role.datastream_user]
}
