terraform {
  required_version = ">= 1.0"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.5"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.4"
    }
    time = {
      source  = "hashicorp/time"
      version = "~> 0.11"
    }
  }
}

provider "google" {
  project = var.gcp_project_id
  region  = var.region
}

# Generate a random suffix for the instance name
resource "random_id" "db_suffix" {
  byte_length = 4
}

# 1. Cloud SQL Instance Configuration (SQL Server 2017)
resource "google_sql_database_instance" "sqlserver_instance" {
  name             = "sqlserver-adventureworks-${random_id.db_suffix.hex}"
  database_version = "SQLSERVER_2017_STANDARD"
  region           = var.region
  root_password    = random_password.sa_password.result

  deletion_protection = false

  settings {
    # SQL Server requires a higher tier than MySQL/PostgreSQL micro instances
    tier = "db-custom-2-3840"

    ip_configuration {
      ipv4_enabled = true

      # Datastream Public IPs for europe-west1
      authorized_networks {
        name  = "datastream-1"
        value = "104.199.6.64/32"
      }
      authorized_networks {
        name  = "datastream-2"
        value = "34.78.213.130/32"
      }
      authorized_networks {
        name  = "datastream-3"
        value = "35.205.33.30/32"
      }
      authorized_networks {
        name  = "datastream-4"
        value = "35.205.125.111/32"
      }
      authorized_networks {
        name  = "datastream-5"
        value = "35.187.27.174/32"
      }
    }

    backup_configuration {
      enabled                        = true
      point_in_time_recovery_enabled = true
      start_time                     = "04:00"
    }
  }
}

# 2. Random SA Password Generation
resource "random_password" "sa_password" {
  length  = 16
  special = true
}

# Save database credentials locally after the database import completes.
resource "local_file" "db_credentials" {
  filename        = "${path.module}/adventureworks_credentials.txt"
  file_permission = "0600"

  content = <<EOF
========================================
Database Credentials & Connection Info
========================================
Instance: ${google_sql_database_instance.sqlserver_instance.name}
Host:     ${google_sql_database_instance.sqlserver_instance.public_ip_address}
Port:     1433
Database: AdventureWorksDW2017
Username: sqlserver
Password: ${random_password.sa_password.result}
========================================
EOF

  depends_on = [null_resource.db_bak_import]
}
