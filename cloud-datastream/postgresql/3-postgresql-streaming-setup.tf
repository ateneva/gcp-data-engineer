terraform {
  required_providers {
    postgresql = {
      source  = "cyrilgdn/postgresql"
      version = ">= 1.19.0, < 2.0.0"
    }
  }
}

variable "postgresql_admin_username" {
  description = "PostgreSQL administrator used to configure streaming prerequisites"
  type        = string
  default     = "postgres"
locals {
  postgresql_stream_configs = {
    for file in fileset(path.module, "streams/*.yaml") :
    trimsuffix(basename(file), ".yaml") => yamldecode(file("${path.module}/${file}"))
  }

  postgresql_connection_config = yamldecode(
    file("${path.module}/connections/dvdrental.yaml")
  )
}

variable "postgresql_admin_password" {
  description = "Password for the PostgreSQL administrator"
  type        = string
  sensitive   = true
}

provider "postgresql" {
  host     = var.postgresql_hostname
  port     = 5432
  database = var.postgresql_db
  username = var.postgresql_admin_username
  password = var.postgresql_admin_password
  sslmode  = "require"
}

// Import the Datastream role created in the PostgreSQL source database.
import {
  to = postgresql_role.datastream_user
  id = var.postgresql_username
}

resource "postgresql_role" "datastream_user" {
  name           = var.postgresql_username
  login          = true
  replication    = true
  roles          = ["cloudsqlsuperuser"]
  skip_drop_role = true
}

resource "postgresql_grant" "datastream_schema_usage" {
  database    = var.postgresql_db
  role        = postgresql_role.datastream_user.name
  schema      = "public"
  object_type = "schema"
  privileges  = ["USAGE"]
}

resource "postgresql_grant" "datastream_table_select" {
  database    = var.postgresql_db
  role        = postgresql_role.datastream_user.name
  schema      = "public"
  object_type = "table"
  privileges  = ["SELECT"]
}

resource "postgresql_default_privileges" "datastream_future_table_select" {
  database    = var.postgresql_db
  owner       = var.postgresql_admin_username
  role        = postgresql_role.datastream_user.name
  schema      = "public"
  object_type = "table"
  privileges  = ["SELECT"]
}

resource "postgresql_publication" "dvdrental" {
  for_each   = local.postgresql_stream_configs
  name       = each.value.source.publication
  database   = local.postgresql_credentials.database
  all_tables = true
}

resource "postgresql_replication_slot" "dvdrental" {
  for_each = local.postgresql_stream_configs
  name     = each.value.source.replication_slot
  database = local.postgresql_credentials.database
  plugin   = "pgoutput"
}
