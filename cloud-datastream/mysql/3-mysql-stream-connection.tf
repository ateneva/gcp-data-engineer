
locals {
  mysql_connections = {
    for file in fileset(path.module, "connections/*.yaml") :
    trimsuffix(basename(file), ".yaml") => yamldecode(file("${path.module}/${file}"))
  }
}

data "google_secret_manager_secret_version" "mysql_credentials" {
  for_each = local.mysql_connections

  secret  = "projects/data-geeking-gcp/secrets/${each.value.credentials_secret_id}"
  version = "latest"
}

locals {
  mysql_credentials = {
    for connection, secret_version in data.google_secret_manager_secret_version.mysql_credentials :
    connection => jsondecode(secret_version.secret_data)
  }
}

resource "google_datastream_connection_profile" "mysql_cp" {
  for_each = local.mysql_connections

  connection_profile_id = each.value.connection_profile_id
  display_name          = each.value.display_name
  location              = each.value.location

  mysql_profile {
    hostname = local.mysql_credentials[each.key].host
    port     = local.mysql_credentials[each.key].port
    username = local.mysql_credentials[each.key].username
    password = local.mysql_credentials[each.key].password
  }
}
