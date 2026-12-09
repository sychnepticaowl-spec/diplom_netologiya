resource "yandex_compute_snapshot_schedule" "daily" {
  name        = "daily"
  description = "Ежедневные снимки дисков всех шести ВМ, срок хранения 168 часов"

  schedule_policy {
    expression = "30 1 * * *"
  }

  retention_period = "168h"

  snapshot_spec {
    description = "diplom daily"
  }

  disk_ids = concat(
    [
      module.bastion.disk_id,
      module.zabbix.disk_id,
      module.elasticsearch.disk_id,
      module.kibana.disk_id,
      module.zabbix_web.disk_id,
    ],
    [for inst in data.yandex_compute_instance.web : inst.boot_disk[0].disk_id],
  )
}
