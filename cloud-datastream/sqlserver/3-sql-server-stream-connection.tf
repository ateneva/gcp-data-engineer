data "google_secret_manager_secret_version" "sqlserver_credentials" {
  secret  = "projects/data-geeking-gcp/secrets/sqlserver-adventureworks-db-credentials"
  version = "latest"
}

locals {
  sqlserver_credentials = jsondecode(
    data.google_secret_manager_secret_version.sqlserver_credentials.secret_data
  )
}

# 1. SQL Server Connection Profile (Source)
resource "google_datastream_connection_profile" "sqlserver_cp" {
  connection_profile_id = "sql-server-cp"
  display_name          = "sql-server-adventureworks-cp"
  location              = "europe-west1"

  sql_server_profile {
    hostname = local.sqlserver_credentials.host
    port     = local.sqlserver_credentials.port
    username = local.sqlserver_credentials.username
    password = local.sqlserver_credentials.password
    database = local.sqlserver_credentials.database
  }
}
