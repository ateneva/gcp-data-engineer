locals {
  postgresql_connections_by_file = {
    for file in fileset(path.module, "connections/*.yaml") :
    trimsuffix(basename(file), ".yaml") => yamldecode(file("${path.module}/${file}"))
  }

  postgresql_connection_key_by_id = {
    for key, connection in local.postgresql_connections_by_file :
    connection.connection_profile_id => key
  }
}

data "google_secret_manager_secret_version" "postgresql_credentials" {
  for_each = local.postgresql_connections_by_file

  secret  = "projects/data-geeking-gcp/secrets/${each.value.credentials_secret_id}"
  version = "latest"
}

locals {
  postgresql_credentials = {
    for connection, secret_version in data.google_secret_manager_secret_version.postgresql_credentials :
    connection => jsondecode(secret_version.secret_data)
  }
}

resource "google_datastream_connection_profile" "postgres_cp" {
  for_each = local.postgresql_connections_by_file

  connection_profile_id = each.value.connection_profile_id
  display_name          = each.value.display_name
  location              = each.value.location

  postgresql_profile {
    hostname = local.postgresql_credentials[each.key].host
    port     = local.postgresql_credentials[each.key].port
    username = local.postgresql_credentials[each.key].datastream_username
    password = local.postgresql_credentials[each.key].datastream_password
    database = local.postgresql_credentials[each.key].database
  }
}
