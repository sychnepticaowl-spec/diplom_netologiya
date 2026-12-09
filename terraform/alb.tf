resource "yandex_alb_backend_group" "web" {
  name = "web"

  http_backend {
    name             = "web-http"
    port             = 80
    target_group_ids = [yandex_compute_instance_group.web.application_load_balancer[0].target_group_id]

    load_balancing_config {
      panic_threshold = 50
    }

    healthcheck {
      timeout             = "2s"
      interval            = "5s"
      healthy_threshold   = 2
      unhealthy_threshold = 2
      healthcheck_port    = 80

      http_healthcheck {
        path = "/"
      }
    }
  }
}

resource "yandex_alb_http_router" "web" {
  name = "web"
}

resource "yandex_alb_virtual_host" "web" {
  name           = "web"
  http_router_id = yandex_alb_http_router.web.id

  route {
    name = "root"
    http_route {
      http_match {
        path {
          prefix = "/"
        }
      }
      http_route_action {
        backend_group_id = yandex_alb_backend_group.web.id
        timeout          = "30s"
      }
    }
  }
}

resource "yandex_alb_target_group" "zabbix" {
  name = "zabbix"

  target {
    subnet_id  = yandex_vpc_subnet.public_e.id
    ip_address = module.zabbix_web.internal_ip
  }
}

resource "yandex_alb_backend_group" "zabbix" {
  name = "zabbix"

  http_backend {
    name             = "zabbix-http"
    port             = 80
    target_group_ids = [yandex_alb_target_group.zabbix.id]

    load_balancing_config {
      panic_threshold = 50
    }

    healthcheck {
      timeout             = "2s"
      interval            = "5s"
      healthy_threshold   = 2
      unhealthy_threshold = 2
      healthcheck_port    = 80

      http_healthcheck {
        path = "/"
      }
    }
  }
}

resource "yandex_alb_virtual_host" "zabbix" {
  name           = "zabbix"
  http_router_id = yandex_alb_http_router.web.id
  authority      = ["zabbix.${var.domain}"]

  route {
    name = "root"
    http_route {
      http_match {
        path {
          prefix = "/"
        }
      }
      http_route_action {
        backend_group_id = yandex_alb_backend_group.zabbix.id
        timeout          = "60s"
      }
    }
  }
}

resource "yandex_alb_target_group" "kibana" {
  name = "kibana"

  target {
    subnet_id  = yandex_vpc_subnet.public_e.id
    ip_address = module.kibana.internal_ip
  }
}

resource "yandex_alb_backend_group" "kibana" {
  name = "kibana"

  http_backend {
    name             = "kibana-http"
    port             = 5601
    target_group_ids = [yandex_alb_target_group.kibana.id]

    load_balancing_config {
      panic_threshold = 50
    }

    healthcheck {
      timeout             = "3s"
      interval            = "5s"
      healthy_threshold   = 2
      unhealthy_threshold = 2
      healthcheck_port    = 5601

      http_healthcheck {
        path = "/api/status"
      }
    }
  }
}

resource "yandex_alb_virtual_host" "kibana" {
  name           = "kibana"
  http_router_id = yandex_alb_http_router.web.id
  authority      = ["kibana.${var.domain}"]

  route {
    name = "root"
    http_route {
      http_match {
        path {
          prefix = "/"
        }
      }
      http_route_action {
        backend_group_id = yandex_alb_backend_group.kibana.id
        timeout          = "60s"
      }
    }
  }
}

resource "yandex_alb_load_balancer" "web" {
  name       = "web"
  network_id = data.yandex_vpc_network.main.id

  # Минимум платформы — 2 ресурсные единицы на зону. Потолок равен этому
  # минимуму, чтобы счёт за балансировщик не рос сам по себе.
  auto_scale_policy {
    min_zone_size = 2
    max_size      = 4
  }

  allocation_policy {
    location {
      zone_id   = "ru-central1-a"
      subnet_id = yandex_vpc_subnet.public_a.id
    }
    location {
      zone_id   = "ru-central1-d"
      subnet_id = yandex_vpc_subnet.public_d.id
    }
  }

  listener {
    name = "http"
    endpoint {
      address {
        external_ipv4_address {
          address = "89.169.147.8"
        }
      }
      ports = [80]
    }
    http {
      redirects {
        http_to_https = true
      }
    }
  }

  listener {
    name = "https"
    endpoint {
      address {
        external_ipv4_address {
          address = "89.169.147.8"
        }
      }
      ports = [443]
    }
    tls {
      default_handler {
        certificate_ids = [data.yandex_cm_certificate.diplom.id]
        http_handler {
          http_router_id = yandex_alb_http_router.web.id
        }
      }
    }
  }

  security_group_ids = [yandex_vpc_security_group.alb.id]
}
