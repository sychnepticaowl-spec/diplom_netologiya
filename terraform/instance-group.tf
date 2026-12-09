data "yandex_client_config" "client" {}

data "yandex_compute_instance" "web" {
  for_each    = { for inst in yandex_compute_instance_group.web.instances : inst.instance_id => inst }
  instance_id = each.value.instance_id
}

resource "yandex_iam_service_account" "ig" {
  name        = "diplom-ig"
  description = "Создаёт виртуальные машины группы web"
}

resource "yandex_resourcemanager_folder_iam_member" "ig" {
  folder_id = data.yandex_client_config.client.folder_id
  role      = "editor"
  member    = "serviceAccount:${yandex_iam_service_account.ig.id}"
}

# Две машины, по одной в зоне a и d. Диск network-ssd: HDD в этих зонах
# уже занят по 20 ГБ. Потолок в три машины из задания не ставится:
# автомасштаб по CPU требует 100% ядра, а квота даёт только долю 20%.
resource "yandex_compute_instance_group" "web" {
  name               = "web"
  service_account_id = yandex_iam_service_account.ig.id
  depends_on         = [yandex_resourcemanager_folder_iam_member.ig]

  instance_template {
    platform_id = "standard-v3"
    name        = "web-{instance.zone_id}-{instance.index_in_zone}"
    hostname    = "web-{instance.zone_id}-{instance.index_in_zone}"

    resources {
      memory        = 2
      cores         = 2
      core_fraction = 20
    }

    boot_disk {
      mode = "READ_WRITE"
      initialize_params {
        image_id = data.yandex_compute_image.ubuntu.id
        size     = 10
        type     = "network-ssd"
      }
    }

    network_interface {
      network_id         = data.yandex_vpc_network.main.id
      subnet_ids         = [yandex_vpc_subnet.private_a.id, yandex_vpc_subnet.private_d.id]
      security_group_ids = [yandex_vpc_security_group.web.id]
    }

    metadata = {
      ssh-keys  = "ubuntu:${var.ssh_public_key}"
      user-data = file("${path.module}/cloud-init-web.yaml")
    }

    scheduling_policy {
      preemptible = var.preemptible
    }
  }

  # Автомасштаб по CPU требует core_fraction 100. При доле 20% квота
  # ядер это запрещает, поэтому размер фиксированный: по одной машине в зоне.
  scale_policy {
    fixed_scale {
      size = 2
    }
  }

  allocation_policy {
    zones = ["ru-central1-a", "ru-central1-d"]
  }

  deploy_policy {
    max_unavailable  = 1
    max_creating     = 1
    max_expansion    = 0
    max_deleting     = 1
    startup_duration = 180
  }

  application_load_balancer {
    target_group_name        = "web-ig"
    target_group_description = "Цели сайта из Instance Group"
  }
}
