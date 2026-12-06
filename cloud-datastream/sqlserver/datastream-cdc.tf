resource "null_resource" "sqlserver_datastream_cdc_setup" {
  triggers = {
    instance_id = google_sql_database_instance.sqlserver_instance.id
    cdc_script  = filesha256("${path.module}/step_0_enable_cdc.sql")
    safeguard_script = sha256(join("", [
      filesha256("${path.module}/step_1_create_transaction_log_safeguard.sql"),
      filesha256("${path.module}/step_2_create_active_transaction_log.sql"),
      filesha256("${path.module}/step_3_run_active_transaction_log.sql"),
    ]))
  }

  provisioner "local-exec" {
    interpreter = ["/bin/bash", "-c"]

    environment = {
      SQLCMDPASSWORD = random_password.sa_password.result
    }

    command = <<-EOT
      set -euo pipefail

      command -v cloud-sql-proxy >/dev/null 2>&1 || {
        echo "cloud-sql-proxy is required to configure SQL Server CDC." >&2
        exit 1
      }
      command -v sqlcmd >/dev/null 2>&1 || {
        echo "sqlcmd is required to configure SQL Server CDC." >&2
        exit 1
      }

      proxy_log=$(mktemp)
      cloud-sql-proxy --address 127.0.0.1 --port 14330 \
        "${google_sql_database_instance.sqlserver_instance.connection_name}" \
        >"$proxy_log" 2>&1 &
      proxy_pid=$!
      trap 'kill "$proxy_pid" 2>/dev/null || true; wait "$proxy_pid" 2>/dev/null || true; rm -f "$proxy_log"' EXIT

      sleep 5
      if ! kill -0 "$proxy_pid" 2>/dev/null; then
        echo "Cloud SQL Auth Proxy failed to start." >&2
        exit 1
      fi

      sqlcmd -S tcp:127.0.0.1,14330 -U sqlserver -d AdventureWorksDW2017 -C -b \
        -i "${path.module}/step_0_enable_cdc.sql"
      sqlcmd -S tcp:127.0.0.1,14330 -U sqlserver -d AdventureWorksDW2017 -C -b \
        -i "${path.module}/step_1_create_transaction_log_safeguard.sql"
      sqlcmd -S tcp:127.0.0.1,14330 -U sqlserver -d AdventureWorksDW2017 -C -b \
        -i "${path.module}/step_2_create_active_transaction_log.sql"
      sqlcmd -S tcp:127.0.0.1,14330 -U sqlserver -d AdventureWorksDW2017 -C -b \
        -i "${path.module}/step_3_run_active_transaction_log.sql"
    EOT
  }
}
