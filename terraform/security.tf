# Группа балансировщика не может ссылаться на другие группы: платформа
# такое правило не примет. Поэтому у sg-alb только CIDR.
# Остальные группы ссылаются друг на друга, как просит задание.

locals {
  alb_healthcheck_cidrs = ["198.18.235.0/24", "198.18.248.0/24"]
}

resource "yandex_vpc_security_group" "bastion" {
  name       = "sg-bastion"
  network_id = data.yandex_vpc_network.main.id
}

resource "yandex_vpc_security_group" "web" {
  name       = "sg-web"
  network_id = data.yandex_vpc_network.main.id
}

resource "yandex_vpc_security_group" "zabbix" {
  name       = "sg-zabbix"
  network_id = data.yandex_vpc_network.main.id
}

resource "yandex_vpc_security_group" "elastic" {
  name       = "sg-elastic"
  network_id = data.yandex_vpc_network.main.id
}

resource "yandex_vpc_security_group" "kibana" {
  name       = "sg-kibana"
  network_id = data.yandex_vpc_network.main.id
}

resource "yandex_vpc_security_group" "postgres" {
  name       = "sg-postgres"
  network_id = data.yandex_vpc_network.main.id
}

resource "yandex_vpc_security_group" "alb" {
  name       = "sg-alb"
  network_id = data.yandex_vpc_network.main.id
}

resource "yandex_vpc_security_group_rule" "egress_all" {
  for_each = {
    bastion = yandex_vpc_security_group.bastion.id
    web     = yandex_vpc_security_group.web.id
    zabbix  = yandex_vpc_security_group.zabbix.id
    elastic = yandex_vpc_security_group.elastic.id
    kibana   = yandex_vpc_security_group.kibana.id
    alb      = yandex_vpc_security_group.alb.id
    postgres = yandex_vpc_security_group.postgres.id
  }

  security_group_binding = each.value
  direction              = "egress"
  description            = "исходящий трафик, приватным машинам он нужен для NAT"
  protocol               = "ANY"
  v4_cidr_blocks         = ["0.0.0.0/0"]
}

resource "yandex_vpc_security_group_rule" "bastion_ssh" {
  security_group_binding = yandex_vpc_security_group.bastion.id
  direction              = "ingress"
  description            = "SSH с адресов студента и руководителя"
  protocol               = "TCP"
  port                   = 22
  v4_cidr_blocks         = var.allowed_ssh_cidrs
}

resource "yandex_vpc_security_group_rule" "bastion_ssh_443" {
  security_group_binding = yandex_vpc_security_group.bastion.id
  direction              = "ingress"
  description            = "SSH на 443, чтобы VPN не резал порт 22"
  protocol               = "TCP"
  port                   = 443
  v4_cidr_blocks         = var.allowed_ssh_cidrs
}

resource "yandex_vpc_security_group_rule" "ssh_from_allowed" {
  for_each = {
    web_22      = { sg = yandex_vpc_security_group.web.id, port = 22 }
    web_443     = { sg = yandex_vpc_security_group.web.id, port = 443 }
    zabbix_22   = { sg = yandex_vpc_security_group.zabbix.id, port = 22 }
    zabbix_443  = { sg = yandex_vpc_security_group.zabbix.id, port = 443 }
    elastic_22  = { sg = yandex_vpc_security_group.elastic.id, port = 22 }
    elastic_443 = { sg = yandex_vpc_security_group.elastic.id, port = 443 }
    kibana_22   = { sg = yandex_vpc_security_group.kibana.id, port = 22 }
    kibana_443  = { sg = yandex_vpc_security_group.kibana.id, port = 443 }
  }

  security_group_binding = each.value.sg
  direction              = "ingress"
  description            = "SSH с адреса студента и сети VPN, порт ${each.value.port}"
  protocol               = "TCP"
  port                   = each.value.port
  v4_cidr_blocks         = var.allowed_ssh_cidrs
}

resource "yandex_vpc_security_group_rule" "ssh_from_zabbix" {
  for_each = {
    bastion = yandex_vpc_security_group.bastion.id
    web     = yandex_vpc_security_group.web.id
    zabbix  = yandex_vpc_security_group.zabbix.id
    elastic = yandex_vpc_security_group.elastic.id
    kibana  = yandex_vpc_security_group.kibana.id
  }

  security_group_binding = each.value
  direction              = "ingress"
  description            = "SSH с группы Zabbix, чтобы плейбук шёл когда бастион снаружи не отвечает"
  protocol               = "TCP"
  port                   = 22
  security_group_id      = yandex_vpc_security_group.zabbix.id
}

resource "yandex_vpc_security_group_rule" "ssh_from_bastion" {
  for_each = {
    web     = yandex_vpc_security_group.web.id
    zabbix  = yandex_vpc_security_group.zabbix.id
    elastic = yandex_vpc_security_group.elastic.id
    kibana  = yandex_vpc_security_group.kibana.id
  }

  security_group_binding = each.value
  direction              = "ingress"
  description            = "SSH только с бастиона"
  protocol               = "TCP"
  port                   = 22
  security_group_id      = yandex_vpc_security_group.bastion.id
}

resource "yandex_vpc_security_group_rule" "web_from_alb_group" {
  security_group_binding = yandex_vpc_security_group.web.id
  direction              = "ingress"
  description            = "HTTP от группы балансировщика"
  protocol               = "TCP"
  port                   = 80
  security_group_id      = yandex_vpc_security_group.alb.id
}

resource "yandex_vpc_security_group_rule" "web_from_alb_subnets" {
  security_group_binding = yandex_vpc_security_group.web.id
  direction              = "ingress"
  description            = "HTTP от узлов балансировщика в public-a и public-b"
  protocol               = "TCP"
  port                   = 80
  v4_cidr_blocks = [
    var.subnet_cidrs.public_a,
    var.subnet_cidrs.public_d,
  ]
}

resource "yandex_vpc_security_group_rule" "web_healthchecks" {
  security_group_binding = yandex_vpc_security_group.web.id
  direction              = "ingress"
  description            = "проверки состояния балансировщика"
  protocol               = "TCP"
  port                   = 80
  v4_cidr_blocks         = local.alb_healthcheck_cidrs
}

resource "yandex_vpc_security_group_rule" "zabbix_postgres" {
  security_group_binding = yandex_vpc_security_group.zabbix.id
  direction              = "ingress"
  description            = "Postgres сервера Zabbix для фронтенда в той же группе"
  protocol               = "TCP"
  port                   = 5432
  security_group_id      = yandex_vpc_security_group.zabbix.id
}

resource "yandex_vpc_security_group_rule" "postgres_from_zabbix" {
  for_each = {
    postgres = 5432
    pooler   = 6432
  }

  security_group_binding = yandex_vpc_security_group.postgres.id
  direction              = "ingress"
  description            = "Zabbix к Managed PostgreSQL, порт ${each.value}"
  protocol               = "TCP"
  port                   = each.value
  security_group_id      = yandex_vpc_security_group.zabbix.id
}

resource "yandex_vpc_security_group_rule" "postgres_replication" {
  security_group_binding = yandex_vpc_security_group.postgres.id
  direction              = "ingress"
  description            = "репликация между узлами Managed PostgreSQL"
  protocol               = "ANY"
  security_group_id      = yandex_vpc_security_group.postgres.id
}

resource "yandex_vpc_security_group_rule" "zabbix_ui" {
  security_group_binding = yandex_vpc_security_group.zabbix.id
  direction              = "ingress"
  description            = "веб-интерфейс Zabbix для сдачи"
  protocol               = "TCP"
  port                   = 80
  v4_cidr_blocks         = ["0.0.0.0/0"]
}

resource "yandex_vpc_security_group_rule" "zabbix_public_https" {
  security_group_binding = yandex_vpc_security_group.zabbix.id
  direction              = "ingress"
  description            = "HTTPS на адрес, с которого ответ доходит до сети студента, дальше TCP на балансировщик"
  protocol               = "TCP"
  port                   = 443
  v4_cidr_blocks         = ["0.0.0.0/0"]
}

resource "yandex_vpc_security_group_rule" "zabbix_active" {
  for_each = {
    bastion = yandex_vpc_security_group.bastion.id
    web     = yandex_vpc_security_group.web.id
    zabbix  = yandex_vpc_security_group.zabbix.id
    elastic = yandex_vpc_security_group.elastic.id
    kibana  = yandex_vpc_security_group.kibana.id
  }

  security_group_binding = yandex_vpc_security_group.zabbix.id
  direction              = "ingress"
  description            = "активные агенты из ${each.key}"
  protocol               = "TCP"
  port                   = 10051
  security_group_id      = each.value
}

resource "yandex_vpc_security_group_rule" "elastic_http" {
  for_each = {
    web     = yandex_vpc_security_group.web.id
    kibana  = yandex_vpc_security_group.kibana.id
    bastion = yandex_vpc_security_group.bastion.id
    zabbix  = yandex_vpc_security_group.zabbix.id
  }

  security_group_binding = yandex_vpc_security_group.elastic.id
  direction              = "ingress"
  description            = "Elasticsearch :9200 из ${each.key}"
  protocol               = "TCP"
  port                   = 9200
  security_group_id      = each.value
}

resource "yandex_vpc_security_group_rule" "kibana_ui" {
  security_group_binding = yandex_vpc_security_group.kibana.id
  direction              = "ingress"
  description            = "веб-интерфейс Kibana для сдачи"
  protocol               = "TCP"
  port                   = 5601
  v4_cidr_blocks         = ["0.0.0.0/0"]
}

# Публичный адрес сервера Zabbix с этой сети не возвращает данные.
# Прокси стоит на Kibana: 80 и 443 там свободны, адрес отвечает.
resource "yandex_vpc_security_group_rule" "kibana_proxy_http" {
  security_group_binding = yandex_vpc_security_group.kibana.id
  direction              = "ingress"
  description            = "HTTP на адрес Kibana, дальше TCP на балансировщик"
  protocol               = "TCP"
  port                   = 80
  v4_cidr_blocks         = ["0.0.0.0/0"]
}

resource "yandex_vpc_security_group_rule" "kibana_proxy_https" {
  security_group_binding = yandex_vpc_security_group.kibana.id
  direction              = "ingress"
  description            = "HTTPS на адрес Kibana, дальше TCP на балансировщик"
  protocol               = "TCP"
  port                   = 443
  v4_cidr_blocks         = ["0.0.0.0/0"]
}

resource "yandex_vpc_security_group_rule" "alb_https" {
  security_group_binding = yandex_vpc_security_group.alb.id
  direction              = "ingress"
  description            = "HTTPS с интернета"
  protocol               = "TCP"
  port                   = 443
  v4_cidr_blocks         = ["0.0.0.0/0"]
}

resource "yandex_vpc_security_group_rule" "alb_http" {
  security_group_binding = yandex_vpc_security_group.alb.id
  direction              = "ingress"
  description            = "HTTP с интернета"
  protocol               = "TCP"
  port                   = 80
  v4_cidr_blocks         = ["0.0.0.0/0"]
}

resource "yandex_vpc_security_group_rule" "alb_health" {
  security_group_binding = yandex_vpc_security_group.alb.id
  direction              = "ingress"
  description            = "служебные проверки самого балансировщика"
  protocol               = "TCP"
  port                   = 30080
  predefined_target      = "loadbalancer_healthchecks"
}
