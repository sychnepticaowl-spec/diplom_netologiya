#!/usr/bin/env bash
# Ставит Ansible на бастион и копирует туда плейбук, сайт и приватный ключ.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
key="${SSH_KEY:-$HOME/.ssh/id_ed25519}"
port="${SSH_PORT:-443}"
ip=$(terraform -chdir="$root/terraform" output -raw bastion_ip)

if [[ ! -f "$key" ]]; then
  echo "Нет приватного ключа $key. Укажи его в SSH_KEY." >&2
  exit 1
fi

ssh -i "$key" -p "$port" -o StrictHostKeyChecking=accept-new "ubuntu@${ip}" \
  'sudo apt-get update && sudo DEBIAN_FRONTEND=noninteractive apt-get install -y ansible'

ssh -i "$key" -p "$port" "ubuntu@${ip}" 'mkdir -p ~/diplom ~/.ssh && chmod 700 ~/.ssh'
scp -i "$key" -P "$port" -r "$root/ansible" "$root/site" "ubuntu@${ip}:~/diplom/"
scp -i "$key" -P "$port" "$key" "ubuntu@${ip}:.ssh/id_ed25519"
ssh -i "$key" -p "$port" "ubuntu@${ip}" 'chmod 600 ~/.ssh/id_ed25519'

echo "Бастион готов: ssh -i $key ubuntu@${ip}"
echo "Дальше: export ZABBIX_ADMIN_PASSWORD='...' && ./scripts/run-ansible.sh"
