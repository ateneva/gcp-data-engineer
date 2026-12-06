# 1. SQL Server Connection Profile (Source)
resource "google_datastream_connection_profile" "sqlserver_cp" {
  connection_profile_id = "sql-server-cp"
  display_name          = "sql-server-adventureworks-cp"
  location              = "europe-west1"

  sql_server_profile {
    hostname = google_sql_database_instance.sqlserver_instance.public_ip_address
    port     = 1433
    username = "sqlserver"
    password = random_password.sa_password.result
    database = "AdventureWorksDW2017"
  }
}
