# Setup Prerequisites

- [Setup Prerequisites](#setup-prerequisites)
  - [SQL Server Streaming Prerequisites](#sql-server-streaming-prerequisites)
    - [How to enable CDC for SQL Server via Terraform](#how-to-enable-cdc-for-sql-server-via-terraform)
      - [How to install `sqlcmd` on Ubuntu/Debian Machine](#how-to-install-sqlcmd-on-ubuntudebian-machine)
  - [GCP Streaming Prerequisites](#gcp-streaming-prerequisites)
  - [Stream Configuration](#stream-configuration)
  - [More info](#more-info)

## SQL Server Streaming Prerequisites

- a SQL Server database exists
- Change Data Capture (CDC) is enabled for the database and tables

```sql
-- Enable CDC for the database
EXEC msdb.dbo.gcloudsql_cdc_enable_db 'AdventureWorksDW2017';

-- Enable CDC for the dbo schema tables
EXEC sys.sp_cdc_enable_table
    @source_schema = N'dbo',
    @source_name = N'DimCustomer',
    @role_name = NULL,
    @supports_net_changes = 0;
```

- snapshot isolation is enabled for consistent backfills

```sql
-- Enable snapshot isolation for consistent backfills
ALTER DATABASE AdventureWorksDW2017 SET ALLOW_SNAPSHOT_ISOLATION ON;
```

- the transaction log is retained long enough for Datastream to process changes

```sql
USE [app_db];
GO

EXEC sys.sp_cdc_change_job
  @job_type = N'cleanup',
  @retention = 10080; -- 7 days in minutes (max 52494800)
GO
```

- primary keys have been defined for the tables being replicated
  > NB! Missing primary keys will result in streaming errors

```sql
ALTER TABLE dbo.DimCustomer
ADD CONSTRAINT PK_DimCustomer PRIMARY KEY (CustomerKey);
```

---

### How to enable CDC for SQL Server via Terraform

The Terraform CDC setup in `cloud-datastream/sqlserver/3-sql-server-streaming-setup.tf`
uses the Cloud SQL Auth Proxy and `sqlcmd` to run the scripts in this directory:

- `step_0_grant_sql_agent_reader_role.sql`
  > grants the current SQL user SQL Agent reader access so schedule metadata can be queried

- `step_0_enable_cdc.sql`
  > enables CDC for the database and every user table in the `dbo` schema, starts the capture job, and enables snapshot isolation

- `step_1_create_transaction_log_safeguard.sql`
  > creates the transaction-log safeguard procedure and table

- `step_2_create_active_transaction_log.sql`
  > creates the SQL Server Agent job setup procedure

- `step_3_run_active_transaction_log.sql`
  > starts the safeguard job with a 3,600-minute (60-hour) retention window

The machine running Terraform needs `cloud-sql-proxy`, Microsoft `sqlcmd`, and
Google credentials with `roles/cloudsql.client`. The SQL user must be able to
add itself to `msdb`'s `SQLAgentReaderRole`; if Cloud SQL denies that grant,
have an administrator run the role grant before applying this configuration:

```sql
USE msdb;
ALTER ROLE [SQLAgentReaderRole] ADD MEMBER [sqlserver];
```

#### How to install `sqlcmd` on Ubuntu/Debian Machine

```bash
curl -fsSL https://packages.microsoft.com/keys/microsoft.asc | sudo gpg --dearmor -o /usr/share/keyrings/microsoft-prod.gpg
curl -fsSL https://packages.microsoft.com/config/ubuntu/22.04/prod.list | sudo tee /etc/apt/sources.list.d/mssql-release.list
sudo apt-get update
sudo ACCEPT_EULA=Y apt-get install -y mssql-tools18 unixodbc-dev

echo 'export PATH="$PATH:/opt/mssql-tools18/bin"' >> ~/.bashrc
source ~/.bashrc
command -v sqlcmd
```

---

## GCP Streaming Prerequisites

The following GCP infrastructure must be in place before a stream can be created:

- a BigQuery dataset where data will be replicated
- a Datastream service account with the following permissions

```plaintext
roles/bigquery.dataEditor
roles/datastream.admin
```

- the SQL Server credentials are stored in Secret Manager

  - apply `cloud-sql/sql-server/adventureworks` first to create
    `sqlserver-adventureworks-db-credentials`

  - connection profiles are configured by YAML files in
    `cloud-datastream/sqlserver/connections/`. Each file names a secret through
    `credentials_secret_id`; Terraform reads the latest secret version for host,
    port, username, password, database, and instance connection information.
    Stream `source.connection` values reference a profile's
    `connection_profile_id`.

  - do not put credentials in Terraform variables or source-controlled files

  - the identity running Terraform needs `roles/secretmanager.secretAccessor`

- Datastream connection profiles and the BigQuery destination dataset are created
  by the Terraform files in this directory

- stream configurations are loaded from
  `cloud-datastream/sqlserver/streams/*.yaml`. Each file creates one stream;
  its filename without `.yaml` is the Terraform instance key. Use
  `source.schema` and optional `source.tables` to select SQL Server objects,
  and `destination.write_mode` to choose `append` or `merge`.

```tf
sql_server_profile {
  hostname = local.sqlserver_credentials[each.key].host
  port     = local.sqlserver_credentials[each.key].port
  username = local.sqlserver_credentials[each.key].username
  password = local.sqlserver_credentials[each.key].password
  database = local.sqlserver_credentials[each.key].database
}
```

---

## Stream Configuration

The example in `streams/adventureworks.yaml`:

- creates a stream for all tables in the `dbo` schema of
  `AdventureWorksDW2017`

- uses `MERGE` mode for new records for all tables

- backfills all included tables when the stream is created

- publishes changes to the `adventureworks_streaming` BigQuery dataset

- uses a 15-minute BigQuery data freshness setting
- starts the stream after CDC setup completes

SQL Server source selection is configured with a schema and, optionally,
explicit tables:

```yaml
source:
  connection: "sql-server-cp"
  schema: "dbo"
  # tables:
  #   - "DimCustomer"
```

- The source and destination connection profiles must be valid before the stream
starts.

- The example uses `create_without_validation: true`, so verify
the CDC setup, credentials, and authorized networks before applying it.

---

## More info

- <https://docs.cloud.google.com/datastream/docs/sources-sqlserver>

- <https://docs.cloud.google.com/datastream/docs/configure-cloudsql-sqlserver>
