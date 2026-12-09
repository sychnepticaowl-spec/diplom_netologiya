# Два узла Managed PostgreSQL. Квота mdb.cpu.count равна 2, а самый
# маленький пресет — 2 ядра, поэтому второй узел может не поместиться.
# Пароль живёт в state, в git его нет.

resource "random_password" "zabbix_pg" {
  length  = 24
  special = false
}

resource "yandex_mdb_postgresql_cluster" "zabbix" {
  name        = "zabbix-pg"
  environment = "PRODUCTION"
  network_id  = data.yandex_vpc_network.main.id

  security_group_ids = [yandex_vpc_security_group.postgres.id]

  config {
    version = 16
    resources {
      resource_preset_id = "b2.medium"
      disk_type_id       = "network-ssd"
      disk_size          = 10
    }
  }

  host {
    name      = "zabbix-pg-a"
    zone      = "ru-central1-a"
    subnet_id = yandex_vpc_subnet.private_a.id
  }

  host {
    name      = "zabbix-pg-d"
    zone      = "ru-central1-d"
    subnet_id = yandex_vpc_subnet.private_d.id
  }

  user {
    name     = "zabbix"
    password = random_password.zabbix_pg.result
  }

  database {
    name  = "zabbix"
    owner = "zabbix"
  }
}

output "zabbix_pg_host" {
  description = "Адрес мастера Managed PostgreSQL"
  value       = "c-${yandex_mdb_postgresql_cluster.zabbix.id}.rw.mdb.yandexcloud.net"
}

output "zabbix_pg_password" {
  description = "Пароль пользователя zabbix в Managed PostgreSQL"
  value       = random_password.zabbix_pg.result
  sensitive   = true
}
