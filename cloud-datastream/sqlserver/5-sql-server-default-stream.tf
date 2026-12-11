
# 5. Datastream Stream
resource "google_datastream_stream" "adventureworks_cdc_stream" {
  stream_id                 = "adventureworks-cdc-stream"
  display_name              = "adventureworks-cdc-stream"
  location                  = "europe-west1"
  create_without_validation = true

  source_config {
    source_connection_profile = google_datastream_connection_profile.sqlserver_cp[
      local.sqlserver_connection_key_by_id["adventureworks-sql-server"]
    ].id
    sql_server_source_config {
      # Use change_tables {} to read from CDC change tables rather than transaction logs
      change_tables {}

      # Include all tables in the AdventureWorksDW2017 database
      include_objects {
        schemas {
          schema = "dbo"
        }
      }
    }
  }

  destination_config {
    destination_connection_profile = google_datastream_connection_profile.adventureworks_bq.id
    bigquery_destination_config {
      data_freshness = "900s" # 15 minutes
      single_target_dataset {
        dataset_id = "projects/data-geeking-gcp/datasets/adventureworks_streaming"
      }
    }
  }

  backfill_all {}

  # CDC setup completes before Terraform starts the stream.
  desired_state = "RUNNING"
  depends_on    = [null_resource.sqlserver_datastream_cdc_setup]
}
