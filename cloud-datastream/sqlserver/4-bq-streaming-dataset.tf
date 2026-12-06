
// 4. Create or Import (if already exists) BigQuery dataset for the dvdrental database

import {
  to = google_bigquery_dataset.adventureworks_bq
  id = "projects/data-geeking-gcp/datasets/adventureworks_streaming"
}

resource "google_bigquery_dataset" "adventureworks_bq" {
  dataset_id  = "adventureworks_streaming"
  location    = "europe-west1"
  description = "This dataset stores streaming data from the adventureworks PostgreSQL database"
}
