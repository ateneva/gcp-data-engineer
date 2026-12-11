
locals {
  sqlserver_stream_configs = {
    for file in fileset(path.module, "streams/*.yaml") :
    trimsuffix(basename(file), ".yaml") => yamldecode(file("${path.module}/${file}"))
  }
}

resource "google_datastream_stream" "adventureworks_stream" {
  for_each = local.sqlserver_stream_configs

  stream_id                 = each.value.stream_id
  display_name              = each.value.display_name
  location                  = each.value.location
  create_without_validation = try(each.value.create_without_validation, false)

  desired_state = each.value.desired_state

  source_config {
    source_connection_profile = google_datastream_connection_profile.sqlserver_cp[
      local.sqlserver_connection_key_by_id[each.value.source.connection]
    ].id

    sql_server_source_config {
      # Use change_tables {} to read from CDC change tables rather than transaction logs
      change_tables {}

      include_objects {
        schemas {
          schema = each.value.source.schema

          dynamic "tables" {
            for_each = try(each.value.source.tables, [])
            content {
              table = tables.value
            }
          }
        }
      }
    }
  }

  destination_config {
    destination_connection_profile = google_datastream_connection_profile.adventureworks_bq.id

    bigquery_destination_config {
      data_freshness = each.value.destination.data_freshness

      single_target_dataset {
        dataset_id = each.value.destination.dataset_id
      }

      dynamic "append_only" {
        for_each = each.value.destination.write_mode == "append" ? [1] : []
        content {}
      }

      dynamic "merge" {
        for_each = each.value.destination.write_mode == "merge" ? [1] : []
        content {}
      }
    }
  }

  dynamic "backfill_all" {
    for_each = try(each.value.backfill.enabled, false) ? [1] : []
    content {}
  }

  dynamic "backfill_none" {
    for_each = try(each.value.backfill.enabled, false) ? [] : [1]
    content {}
  }

  depends_on = [null_resource.sqlserver_datastream_cdc_setup]
}
