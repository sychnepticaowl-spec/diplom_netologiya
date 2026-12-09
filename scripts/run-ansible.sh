#!/usr/bin/env bash
# Запускает плейбук на бастионе. Пароль Zabbix берётся из окружения и в репозиторий не пишется.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
key="${SSH_KEY:-$HOME/.ssh/id_ed25519}"
port="${SSH_PORT:-443}"
ip=$(terraform -chdir="$root/terraform" output -raw bastion_ip)

if [[ -z "${ZABBIX_ADMIN_PASSWORD:-}" || ${#ZABBIX_ADMIN_PASSWORD} -lt 9 ]]; then
  echo "Задай ZABBIX_ADMIN_PASSWORD длиннее 8 символов." >&2
  exit 1
fi

quoted=$(printf '%q' "$ZABBIX_ADMIN_PASSWORD")
db_host=$(terraform -chdir="$root/terraform" output -raw zabbix_pg_host)
db_pass=$(terraform -chdir="$root/terraform" output -raw zabbix_pg_password)
if [[ -z "$db_host" || -z "$db_pass" ]]; then
  echo "В выводе Terraform нет адреса или пароля Managed PostgreSQL." >&2
  exit 1
fi
db_exports="export ZABBIX_DB_HOST=$(printf '%q' "$db_host"); export ZABBIX_DB_PASSWORD=$(printf '%q' "$db_pass"); "
extra=""
if (($#)); then
  extra=$(printf ' %q' "$@")
fi

ssh_base=(-i "$key" -o StrictHostKeyChecking=accept-new -o ConnectTimeout=30)
ssh "${ssh_base[@]}" -p "$port" "ubuntu@${ip}" 'mkdir -p ~/diplom'
scp "${ssh_base[@]}" -P "$port" -r "$root/ansible" "$root/site" "ubuntu@${ip}:~/diplom/"
ssh "${ssh_base[@]}" -p "$port" "ubuntu@${ip}" \
  "bash -lc \"${db_exports}export ZABBIX_ADMIN_PASSWORD=${quoted}; cd ~/diplom/ansible && ansible-playbook site.yml${extra}\""
