resource "google_project_service" "secretmanager" {
  project            = var.gcp_project_id
  service            = "secretmanager.googleapis.com"
  disable_on_destroy = false
}

resource "google_secret_manager_secret" "sakila_db_credentials" {
  project   = var.gcp_project_id
  secret_id = "sakila-mysql-db-credentials"

  replication {
    auto {}
  }

  depends_on = [
    google_project_service.secretmanager,
    google_sql_database_instance.mysql_instance,
    google_sql_database.sakilla_db,
    google_sql_user.db_user,
  ]
}

resource "google_secret_manager_secret_version" "sakila_db_credentials" {
  secret = google_secret_manager_secret.sakila_db_credentials.id
  secret_data = jsonencode({
    instance_name       = google_sql_database_instance.mysql_instance.name
    instance_connection = google_sql_database_instance.mysql_instance.connection_name
    host                = google_sql_database_instance.mysql_instance.public_ip_address
    port                = 3306
    database            = google_sql_database.sakilla_db.name
    username            = google_sql_user.db_user.name
    password            = random_password.db_password.result
  })
}
