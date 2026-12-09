terraform {
  required_providers {
    yandex = {
      source  = "yandex-cloud/yandex"
      version = ">= 0.140.0, < 1.0.0"
    }
  }
}

resource "yandex_compute_instance" "this" {
  name                      = var.name
  hostname                  = var.name
  platform_id               = "standard-v3"
  zone                      = var.zone
  allow_stopping_for_update = true

  resources {
    cores         = 2
    memory        = var.memory
    core_fraction = 20
  }

  boot_disk {
    initialize_params {
      image_id = var.image_id
      size     = 10
      type     = var.disk_type
    }
  }

  network_interface {
    subnet_id          = var.subnet_id
    nat                = var.nat
    security_group_ids = var.security_group_ids
  }

  scheduling_policy {
    preemptible = var.preemptible
  }

  metadata = merge(
    {
      ssh-keys = "ubuntu:${trimspace(var.ssh_public_key)}"
    },
    var.user_data == "" ? {} : { user-data = var.user_data },
  )
}
