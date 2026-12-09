variable "ssh_public_key" {
  type        = string
  description = "Публичный SSH-ключ пользователя ubuntu, одной строкой, без префикса username."
}

variable "allowed_ssh_cidrs" {
  type        = list(string)
  description = "Откуда пускать SSH на бастион: свой IP и IP руководителя, в виде /32."

  validation {
    condition     = length(var.allowed_ssh_cidrs) > 0
    error_message = "Нужен хотя бы один CIDR для SSH на бастион."
  }
}

variable "domain" {
  type        = string
  description = "Домен сайта. Поддомены zabbix и kibana идут на тот же балансировщик."
  default     = "sychdpzabbix.ru"
}

variable "preemptible" {
  type        = bool
  description = "Прерываемые ВМ дешевле, но их могут выключить в течение суток. Перед сдачей поставь false и заново прогони Ansible: смена флага пересоздаёт машину."
  default     = true
}

variable "subnet_cidrs" {
  type = object({
    public_a  = string
    public_d  = string
    public_e  = string
    private_a = string
    private_d = string
    private_e = string
  })
  default = {
    public_a  = "10.10.0.0/24"
    public_d  = "10.10.2.0/24"
    public_e  = "10.10.3.0/24"
    private_a = "10.20.0.0/24"
    private_d = "10.20.2.0/24"
    private_e = "10.20.3.0/24"
  }
}
