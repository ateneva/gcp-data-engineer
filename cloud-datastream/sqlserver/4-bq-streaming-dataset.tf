
// 4. Create the BigQuery dataset for the AdventureWorks database
resource "google_bigquery_dataset" "adventureworks_bq" {
  dataset_id  = "adventureworks_streaming"
  location    = "europe-west1"
  description = "This dataset stores streaming data from the AdventureWorks SQL Server database"
}
