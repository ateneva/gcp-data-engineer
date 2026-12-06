locals {
  sqlserver_connections_by_file = {
    for file in fileset(path.module, "connections/*.yaml") :
    trimsuffix(basename(file), ".yaml") => yamldecode(file("${path.module}/${file}"))
  }

  sqlserver_connection_key_by_id = {
    for key, connection in local.sqlserver_connections_by_file :
    connection.connection_profile_id => key
  }

  sqlserver_cdc_connection_keys_by_secret = {
    for connection, config in local.sqlserver_connections_by_file :
    config.credentials_secret_id => connection...
  }

  sqlserver_cdc_setup_keys = toset([
    for connection_keys in values(local.sqlserver_cdc_connection_keys_by_secret) :
    sort(connection_keys)[0]
  ])

  sqlserver_proxy_ports = {
    for index, key in sort(keys(local.sqlserver_connections_by_file)) :
    key => 14330 + index
  }
}

data "google_secret_manager_secret_version" "sqlserver_credentials" {
  for_each = local.sqlserver_connections_by_file

  secret  = "projects/data-geeking-gcp/secrets/${each.value.credentials_secret_id}"
  version = "latest"
}

locals {
  sqlserver_credentials = {
    for connection, secret_version in data.google_secret_manager_secret_version.sqlserver_credentials :
    connection => jsondecode(secret_version.secret_data)
  }
}

resource "google_datastream_connection_profile" "sqlserver_cp" {
  for_each = local.sqlserver_connections_by_file

  connection_profile_id = each.value.connection_profile_id
  display_name          = each.value.display_name
  location              = each.value.location

  sql_server_profile {
    hostname = local.sqlserver_credentials[each.key].host
    port     = local.sqlserver_credentials[each.key].port
    username = local.sqlserver_credentials[each.key].username
    password = local.sqlserver_credentials[each.key].password
    database = local.sqlserver_credentials[each.key].database
  }
}
