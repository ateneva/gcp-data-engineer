# Streaming FAQ

- [Streaming FAQ](#streaming-faq)
  - [Streaming \& Table Partioning](#streaming--table-partioning)
  - [Streaming \& Primary Keys](#streaming--primary-keys)
  - [BQ Tables \& Streaming](#bq-tables--streaming)
  - [Streaming \& GitHub Actions](#streaming--github-actions)

## Streaming & Table Partioning

Creating a stream does not automatically create partitioned tables in BigQuery.

> To optimize downstream usage of streamed tables, the table schema with desired partitioning should be created in BigQuery before the stream is created.

## Streaming & Primary Keys

> If a destination table does not have a primary key, the stream will fail to replicate data for that table.

The stream will continue to replicate data for other tables that have primary keys defined.

> In such cases, the stream will log an error message similar to the following:

![stream errors notice](img/2026-11-29-15-04-06.png)

![stream error log](img/2026-11-29-16-03-48.png)

## BQ Tables & Streaming

> Thus, the optimal setup for destination tables in BigQuery is to have primary keys and the desired partitioning defined.

```sql
CREATE OR REPLACE TABLE `data-geeking-gcp`.dvdrental_streaming.public_payment_partitioned (
    payment_id              INT64 NOT NULL,
    customer_id             INT64,
    staff_id                INT64,
    rental_id               INT64,
    amount                  NUMERIC,
    payment_date            TIMESTAMP,
    datastream_metadata     STRUCT<uuid STRING,
    source_timestamp        INT64,
    change_sequence_number  STRING,
    change_type             STRING,
    sort_keys               ARRAY<STRING>>,
  PRIMARY KEY
    (payment_id) NOT ENFORCED
    )
  PARTITION BY
    DATE_TRUNC(payment_date, MONTH)
  CLUSTER BY
    payment_id;
```

---

## Streaming & GitHub Actions

The following GitHub Actions are in place in this repo to support stream maintenance and management:

- [Start Datastream](https://github.com/ateneva/gcp-data-engineer/actions/workflows/start-datastream.yml)
  
> Code for this action is in the `/.github/workflows/start-datastream.yml` file

- [Pause Datastream](https://github.com/ateneva/gcp-data-engineer/actions/workflows/pause-datastream.yml)

> Code for this action is in the `/.github/workflows/pause-datastream.yml` file

- [Backfill Datastream Object](https://github.com/ateneva/gcp-data-engineer/actions/workflows/backfill-datastream-object.yml)

> Code for this action is in the `/.github/workflows/backfill-datastream-object.yml` file
