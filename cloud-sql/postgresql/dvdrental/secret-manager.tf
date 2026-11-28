resource "google_project_service" "secretmanager" {
  project            = var.gcp_project_id
  service            = "secretmanager.googleapis.com"
  disable_on_destroy = false
}

resource "google_secret_manager_secret" "dvdrental_db_credentials" {
  project   = var.gcp_project_id
  secret_id = "postgres-dvdrental-db-credentials"

  replication {
    auto {}
  }

  depends_on = [
    google_project_service.secretmanager,
    google_sql_database_instance.postgres_dvdrental_instance,
    google_sql_database.dvdrental_db,
    google_sql_user.dvdrental_db_user,
    google_sql_user.datastream_user,
  ]
}

resource "google_secret_manager_secret_version" "dvdrental_db_credentials" {
  secret = google_secret_manager_secret.dvdrental_db_credentials.id
  secret_data = jsonencode({
    instance_name       = google_sql_database_instance.postgres_dvdrental_instance.name
    instance_connection = google_sql_database_instance.postgres_dvdrental_instance.connection_name
    host                = google_sql_database_instance.postgres_dvdrental_instance.public_ip_address
    port                = 5432
    database            = google_sql_database.dvdrental_db.name
    username            = google_sql_user.dvdrental_db_user.name
    password            = random_password.dvdrental_db_password.result
    datastream_username = google_sql_user.datastream_user.name
    datastream_password = random_password.datastream_db_password.result
  })
}
