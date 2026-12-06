resource "null_resource" "sqlserver_datastream_cdc_setup" {
  for_each = local.sqlserver_cdc_setup_keys

  triggers = {
    instance_id           = local.sqlserver_credentials[each.key].instance_name
    credential_version    = data.google_secret_manager_secret_version.sqlserver_credentials[each.key].version
    sql_agent_role_script = filesha256("${path.module}/step_0_grant_sql_agent_reader_role.sql")
    cdc_script            = filesha256("${path.module}/step_0_enable_cdc.sql")
    safeguard_script = sha256(join("", [
      filesha256("${path.module}/step_1_create_transaction_log_safeguard.sql"),
      filesha256("${path.module}/step_2_create_active_transaction_log.sql"),
      filesha256("${path.module}/step_3_run_active_transaction_log.sql"),
    ]))
  }

  provisioner "local-exec" {
    interpreter = ["/bin/bash", "-c"]

    environment = {
      SQLCMDPASSWORD = local.sqlserver_credentials[each.key].password
    }

    command = <<-EOT
      set -euo pipefail

      command -v cloud-sql-proxy >/dev/null 2>&1 || {
        echo "cloud-sql-proxy is required to configure SQL Server CDC." >&2
        exit 1
      }
      sqlcmd_bin=$(command -v sqlcmd || true)
      if [[ -z "$sqlcmd_bin" ]]; then
        for candidate in \
          /opt/homebrew/bin/sqlcmd \
          /usr/local/bin/sqlcmd \
          /opt/mssql-tools18/bin/sqlcmd \
          /opt/mssql-tools/bin/sqlcmd; do
          if [[ -x "$candidate" ]]; then
            sqlcmd_bin="$candidate"
            break
          fi
        done
      fi
      if [[ -z "$sqlcmd_bin" ]]; then
        echo "sqlcmd is required to configure SQL Server CDC. Install it or add it to PATH." >&2
        exit 1
      fi

      proxy_log=$(mktemp)
      cloud-sql-proxy --address 127.0.0.1 --port ${local.sqlserver_proxy_ports[each.key]} \
        "${local.sqlserver_credentials[each.key].instance_connection}" \
        >"$proxy_log" 2>&1 &
      proxy_pid=$!
      trap 'kill "$proxy_pid" 2>/dev/null || true; wait "$proxy_pid" 2>/dev/null || true; rm -f "$proxy_log"' EXIT

      sleep 5
      if ! kill -0 "$proxy_pid" 2>/dev/null; then
        echo "Cloud SQL Auth Proxy failed to start." >&2
        exit 1
      fi

      "$sqlcmd_bin" -S tcp:127.0.0.1,${local.sqlserver_proxy_ports[each.key]} -U "${local.sqlserver_credentials[each.key].username}" \
        -d "msdb" -C -b \
        -i "${path.module}/step_0_grant_sql_agent_reader_role.sql"
      "$sqlcmd_bin" -S tcp:127.0.0.1,${local.sqlserver_proxy_ports[each.key]} -U "${local.sqlserver_credentials[each.key].username}" \
        -d "${local.sqlserver_credentials[each.key].database}" -C -b \
        -i "${path.module}/step_0_enable_cdc.sql"
      "$sqlcmd_bin" -S tcp:127.0.0.1,${local.sqlserver_proxy_ports[each.key]} -U "${local.sqlserver_credentials[each.key].username}" \
        -d "${local.sqlserver_credentials[each.key].database}" -C -b \
        -i "${path.module}/step_1_create_transaction_log_safeguard.sql"
      "$sqlcmd_bin" -S tcp:127.0.0.1,${local.sqlserver_proxy_ports[each.key]} -U "${local.sqlserver_credentials[each.key].username}" \
        -d "${local.sqlserver_credentials[each.key].database}" -C -b \
        -i "${path.module}/step_2_create_active_transaction_log.sql"
      "$sqlcmd_bin" -S tcp:127.0.0.1,${local.sqlserver_proxy_ports[each.key]} -U "${local.sqlserver_credentials[each.key].username}" \
        -d "${local.sqlserver_credentials[each.key].database}" -C -b \
        -i "${path.module}/step_3_run_active_transaction_log.sql"
    EOT
  }
}
