#!/usr/bin/env bash
# Останавливает контур, не удаляя диски. Публичные адреса ВМ освобождаются.
set -euo pipefail

folder=b1gre29rvrbca360cl6r
cloud=b1g8bd31s8r4d37smj6l
yc=/home/user/yandex-cloud/bin/yc
export YC_CLOUD_ID="$cloud"
export YC_FOLDER_ID="$folder"
export YC_TOKEN="$("$yc" iam create-token)"

echo "Балансировщик"
"$yc" application-load-balancer load-balancer stop --name web --folder-id "$folder"

echo "Instance Group"
"$yc" compute instance-group stop --name web --folder-id "$folder"

echo "Виртуальные машины"
for name in bastion elasticsearch kibana zabbix-web zabbix; do
  echo "  $name"
  "$yc" compute instance stop --name "$name" --folder-id "$folder"
done

echo "PostgreSQL"
"$yc" managed-postgresql cluster stop c9qln2ctp6j6rpg881ti

echo "Остановлено. A-записи до следующего start.sh указывают в пустоту."
