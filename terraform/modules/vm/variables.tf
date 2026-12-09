variable "name" {
  type = string
}

variable "zone" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "security_group_ids" {
  type = list(string)
}

variable "nat" {
  type    = bool
  default = false
}

variable "memory" {
  type        = number
  description = "RAM, ГБ"
}

variable "preemptible" {
  type = bool
}

variable "ssh_public_key" {
  type = string
}

variable "image_id" {
  type = string
}

variable "user_data" {
  type    = string
  default = ""
}

variable "disk_type" {
  type    = string
  default = "network-hdd"
}
