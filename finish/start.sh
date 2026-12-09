#!/usr/bin/env bash
# Поднимает остановленный контур. Диски и адреса внутри VPC те же.
# После скрипта четыре A-записи в Timeweb нужно поставить на новый публичный адрес сервера Zabbix.
set -euo pipefail

folder=b1gre29rvrbca360cl6r
cloud=b1g8bd31s8r4d37smj6l
yc=/home/user/yandex-cloud/bin/yc
export YC_CLOUD_ID="$cloud"
export YC_FOLDER_ID="$folder"
export YC_TOKEN="$("$yc" iam create-token)"

echo "PostgreSQL"
"$yc" managed-postgresql cluster start c9qln2ctp6j6rpg881ti

echo "Виртуальные машины"
for name in zabbix zabbix-web elasticsearch kibana bastion; do
  echo "  $name"
  "$yc" compute instance start --name "$name" --folder-id "$folder"
done

echo "Instance Group"
"$yc" compute instance-group start --name web --folder-id "$folder"

echo "Балансировщик"
"$yc" application-load-balancer load-balancer start --name web --folder-id "$folder"

echo
echo "Новый публичный адрес сервера Zabbix. Его записать в A @, www, zabbix, kibana:"
"$yc" compute instance get --name zabbix --folder-id "$folder" --format json \
  | python3 -c 'import json,sys; i=json.load(sys.stdin); print(i["network_interfaces"][0]["primary_v4_address"]["one_to_one_nat"]["address"])'
echo "Балансировщик, его менять в прокси только если это уже не 89.169.147.8:"
"$yc" application-load-balancer load-balancer get --name web --folder-id "$folder" --format json \
  | python3 -c 'import json,sys; lb=json.load(sys.stdin); eps=lb["listeners"][0]["endpoints"]; print(eps[0]["addresses"][0]["external_ipv4_address"]["address"])'
