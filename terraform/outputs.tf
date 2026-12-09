output "bastion_ip" {
  description = "SSH: ssh ubuntu@этот-адрес"
  value       = module.bastion.nat_ip
}

output "zabbix_ip" {
  description = "Веб-интерфейс Zabbix, порт 80"
  value       = module.zabbix_web.nat_ip
}

output "zabbix_server_ip" {
  description = "Сервер Zabbix, только агенты на 10051"
  value       = module.zabbix.nat_ip
}

output "kibana_ip" {
  description = "Kibana, порт 5601"
  value       = module.kibana.nat_ip
}

output "alb_ip" {
  description = "Сайт через балансировщик"
  value       = yandex_alb_load_balancer.web.listener[0].endpoint[0].address[0].external_ipv4_address[0].address
}

output "web_internal_ips" {
  description = "Внутренние адреса машин Instance Group"
  value = {
    for inst in yandex_compute_instance_group.web.instances :
    inst.name => inst.network_interface[0].ip_address
  }
}
