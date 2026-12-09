# Новую сеть создать нельзя: квота vpc.networks.count уже занята
# сетью default, которую облако создало вместе с каталогом.
data "yandex_vpc_network" "main" {
  name = "default"
}

resource "yandex_vpc_gateway" "nat" {
  name = "nat"
  shared_egress_gateway {}
}

resource "yandex_vpc_route_table" "private" {
  name       = "private"
  network_id = data.yandex_vpc_network.main.id

  static_route {
    destination_prefix = "0.0.0.0/0"
    gateway_id         = yandex_vpc_gateway.nat.id
  }
}

resource "yandex_vpc_subnet" "public_a" {
  name           = "public-a"
  zone           = "ru-central1-a"
  network_id     = data.yandex_vpc_network.main.id
  v4_cidr_blocks = [var.subnet_cidrs.public_a]
}

resource "yandex_vpc_subnet" "public_d" {
  name           = "public-d"
  zone           = "ru-central1-d"
  network_id     = data.yandex_vpc_network.main.id
  v4_cidr_blocks = [var.subnet_cidrs.public_d]
}

resource "yandex_vpc_subnet" "public_e" {
  name           = "public-e"
  zone           = "ru-central1-e"
  network_id     = data.yandex_vpc_network.main.id
  v4_cidr_blocks = [var.subnet_cidrs.public_e]
}

resource "yandex_vpc_subnet" "private_a" {
  name           = "private-a"
  zone           = "ru-central1-a"
  network_id     = data.yandex_vpc_network.main.id
  route_table_id = yandex_vpc_route_table.private.id
  v4_cidr_blocks = [var.subnet_cidrs.private_a]
}

resource "yandex_vpc_subnet" "private_d" {
  name           = "private-d"
  zone           = "ru-central1-d"
  network_id     = data.yandex_vpc_network.main.id
  route_table_id = yandex_vpc_route_table.private.id
  v4_cidr_blocks = [var.subnet_cidrs.private_d]
}

resource "yandex_vpc_subnet" "private_e" {
  name           = "private-e"
  zone           = "ru-central1-e"
  network_id     = data.yandex_vpc_network.main.id
  route_table_id = yandex_vpc_route_table.private.id
  v4_cidr_blocks = [var.subnet_cidrs.private_e]
}
