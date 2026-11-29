locals {
  postgresql_stream_configs = {
    for file in fileset(path.module, "streams/*.yaml") :
    trimsuffix(basename(file), ".yaml") => yamldecode(file("${path.module}/${file}"))
    if can(yamldecode(file("${path.module}/${file}")).stream_id)
  }
}

resource "google_datastream_stream" "postgresql_to_bq" {
  for_each = local.postgresql_stream_configs

  stream_id    = each.value.stream_id
  display_name = each.value.display_name
  location     = each.value.location

  desired_state = each.value.desired_state

  source_config {
    source_connection_profile = google_datastream_connection_profile.postgres_cp[
      local.postgresql_connection_key_by_id[each.value.source.connection]
    ].id

    postgresql_source_config {
      replication_slot = each.value.source.replication_slot
      publication      = each.value.source.publication

      include_objects {
        postgresql_schemas {
          schema = lookup(each.value.source, "schema", "public")

          dynamic "postgresql_tables" {
            for_each = each.value.source.tables
            content {
              table = postgresql_tables.value
            }
          }
        }
      }
    }
  }

  destination_config {
    destination_connection_profile = google_datastream_connection_profile.bq_cp.id

    bigquery_destination_config {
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

  depends_on = [
    postgresql_publication.dvdrental,
    postgresql_replication_slot.dvdrental,
  ]
}
