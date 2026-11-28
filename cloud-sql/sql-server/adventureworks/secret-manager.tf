resource "google_project_service" "secretmanager" {
  project            = var.gcp_project_id
  service            = "secretmanager.googleapis.com"
  disable_on_destroy = false
}

resource "google_secret_manager_secret" "adventureworks_db_credentials" {
  project   = var.gcp_project_id
  secret_id = "sqlserver-adventureworks-db-credentials"

  replication {
    auto {}
  }

  depends_on = [
    google_project_service.secretmanager,
    google_sql_database_instance.sqlserver_instance,
    null_resource.db_bak_import,
  ]
}

resource "google_secret_manager_secret_version" "adventureworks_db_credentials" {
  secret = google_secret_manager_secret.adventureworks_db_credentials.id
  secret_data = jsonencode({
    instance_name       = google_sql_database_instance.sqlserver_instance.name
    instance_connection = google_sql_database_instance.sqlserver_instance.connection_name
    host                = google_sql_database_instance.sqlserver_instance.public_ip_address
    port                = 1433
    database            = "AdventureWorksDW2017"
    username            = "sqlserver"
    password            = random_password.sa_password.result
  })
}
