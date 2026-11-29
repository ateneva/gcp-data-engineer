
// 4. Create or Import (if already exists) BigQuery dataset for the dvdrental database

import {
  to = google_bigquery_dataset.dvdrental_bq
  id = "projects/data-geeking-gcp/datasets/dvdrental_streaming"
}

resource "google_bigquery_dataset" "dvdrental_bq" {
  dataset_id  = "dvdrental_streaming"
  location    = "europe-west1"
  description = "This dataset stores streaming data from the dvdrental PostgreSQL database"
}
