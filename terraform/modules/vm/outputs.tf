output "internal_ip" {
  value = yandex_compute_instance.this.network_interface[0].ip_address
}

output "nat_ip" {
  value = yandex_compute_instance.this.network_interface[0].nat_ip_address
}

output "disk_id" {
  value = yandex_compute_instance.this.boot_disk[0].disk_id
}
