data "yandex_compute_image" "ubuntu" {
  family = "ubuntu-2204-lts"
}

module "bastion" {
  source             = "./modules/vm"
  name               = "bastion"
  zone               = "ru-central1-a"
  subnet_id          = yandex_vpc_subnet.public_a.id
  security_group_ids = [yandex_vpc_security_group.bastion.id]
  nat                = true
  memory             = 2
  preemptible        = var.preemptible
  ssh_public_key     = var.ssh_public_key
  image_id           = data.yandex_compute_image.ubuntu.id
  user_data          = file("${path.module}/cloud-init-bastion.yaml")
}

module "zabbix" {
  source             = "./modules/vm"
  name               = "zabbix"
  zone               = "ru-central1-d"
  subnet_id          = yandex_vpc_subnet.public_d.id
  security_group_ids = [yandex_vpc_security_group.zabbix.id]
  nat                = true
  memory             = 4
  preemptible        = var.preemptible
  ssh_public_key     = var.ssh_public_key
  image_id           = data.yandex_compute_image.ubuntu.id
}

module "elasticsearch" {
  source             = "./modules/vm"
  name               = "elasticsearch"
  zone               = "ru-central1-e"
  subnet_id          = yandex_vpc_subnet.private_e.id
  security_group_ids = [yandex_vpc_security_group.elastic.id]
  nat                = false
  memory             = 4
  preemptible        = var.preemptible
  ssh_public_key     = var.ssh_public_key
  image_id           = data.yandex_compute_image.ubuntu.id
}

# Фронтенд отдельно от сервера. HDD в зонах a/d/e уже по 20 ГБ,
# поэтому диск network-ssd: квота SSD 10 ГБ на зону ещё пустая.
module "zabbix_web" {
  source             = "./modules/vm"
  name               = "zabbix-web"
  zone               = "ru-central1-e"
  subnet_id          = yandex_vpc_subnet.public_e.id
  security_group_ids = [yandex_vpc_security_group.zabbix.id]
  nat                = true
  memory             = 2
  disk_type          = "network-ssd"
  preemptible        = var.preemptible
  ssh_public_key     = var.ssh_public_key
  image_id           = data.yandex_compute_image.ubuntu.id
}

module "kibana" {
  source             = "./modules/vm"
  name               = "kibana"
  zone               = "ru-central1-e"
  subnet_id          = yandex_vpc_subnet.public_e.id
  security_group_ids = [yandex_vpc_security_group.kibana.id]
  nat                = true
  memory             = 4
  preemptible        = var.preemptible
  ssh_public_key     = var.ssh_public_key
  image_id           = data.yandex_compute_image.ubuntu.id
}
