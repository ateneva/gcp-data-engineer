
// 2. Create Datastream connection profile for BigQuery destination
resource "google_datastream_connection_profile" "adventureworks_bq" {
  display_name          = "bigquery-adventureworks"
  location              = "europe-west1"
  connection_profile_id = "bigquery-dest"

  bigquery_profile {}
}
