# Диплом: отказоустойчивая инфраструктура с Zabbix

Источник задания: https://github.com/netology-code/sys-diplom/tree/diplom-zabbix

Диплом — это отказоустойчивый сайт в Yandex Cloud: две одинаковые ВМ с nginx за балансировщиком, Zabbix, Elasticsearch и Kibana, ежедневные снимки дисков. Всё собирается Terraform и Ansible. Ниже семь этапов: каждый заканчивается проверкой, следующий опирается на предыдущий.

## Целевая схема

```mermaid
flowchart LR
  user[Пользователь] --> alb[ALB :80 публичная подсеть]
  you[Ты по SSH] --> bastion[bastion :22]
  alb --> weba[web-a nginx]
  alb --> webb[web-b nginx]
  bastion --> weba
  bastion --> webb
  bastion --> es[Elasticsearch]
  weba --> es
  webb --> es
  kibana[Kibana публичная] --> es
  weba --> zabbix[Zabbix публичная]
  webb --> zabbix
  es --> zabbix
  kibana --> zabbix
  bastion --> zabbix
  weba --> nat[NAT]
  webb --> nat
  es --> nat
```

Имена ВМ сразу задай так, чтобы внутренний DNS совпал с inventory. У каждой машины `name` и `hostname` одинаковые, тогда адрес будет `имя.ru-central1.internal`.

| ВМ | Зона | Подсеть | Публичный IP | Роль |
| --- | --- | --- | --- | --- |
| bastion | ru-central1-a | public-a | да | SSH-вход, Ansible |
| web-a | ru-central1-a | private-a | нет | nginx |
| web-b | ru-central1-b | private-b | нет | nginx, копия web-a |
| zabbix | ru-central1-a | public-a | да | сервер и веб-интерфейс |
| elasticsearch | ru-central1-a | private-a | нет | приём логов |
| kibana | ru-central1-a | public-a | да | веб-интерфейс логов |

Минимальный размер: платформа Intel Ice Lake (`standard-v3`), 2 ядра с долей 20%, диск 10 ГБ HDD, прерываемая ВМ. Веб-серверам и бастиону хватит 2 ГБ RAM. Zabbix, Elasticsearch и Kibana заводи с 4 ГБ: на 2 ГБ эти сервисы не держатся. Это компромисс, его надо описать в отчёте. Прерываемая машина живёт не больше суток, поэтому до проверки у руководителя переведи все ВМ в обычный режим.

## Этап 1. Каркас и доступ в облако

Сделай отдельный каталог в Yandex Cloud и сервисный аккаунт с ролями `editor` на этот каталог и `vpc.publicAdmin`, если будешь выдавать публичные IP. Ключ сервисного аккаунта и OAuth-токен положи в домашний каталог. В репозиторий они не попадают. В `.gitignore` сразу добавь `.terraform/`, `*.tfstate`, `*.tfstate.*`, `*.auto.tfvars`, `key.json`, `*.pem`.

Провайдер Terraform читает облако из переменных окружения: `YC_TOKEN` или `YC_SERVICE_ACCOUNT_KEY_FILE`, плюс `YC_CLOUD_ID` и `YC_FOLDER_ID`. Как получить ключ — в [быстром старте Terraform](https://cloud.yandex.ru/docs/tutorials/infrastructure-management/terraform-quickstart#get-credentials). До первого `apply` прочитай [инструкцию по экономии ресурсов](https://github.com/netology-code/devops-materials/blob/master/cloudwork.MD): пока идёт разработка, машины можно останавливать, счёт идёт за диски и публичные IP.

Структура репозитория:

```text
terraform/    сеть, ВМ, балансировщик, расписание снимков
ansible/      inventory, роли nginx, zabbix, elastic
site/         статика, можно взять сайт из домашнего задания
docs/         схема, решения, как проверить
```

На этом этапе зафиксируй таблицу портов. Security group потом просто повторит её.

| Куда | Порт | Откуда |
| --- | --- | --- |
| bastion | 22 | твой IP и IP руководителя |
| web | 22 | группа bastion |
| web | 80 | группа балансировщика |
| zabbix | 80 или 8080 | интернет, чтобы сдать веб-интерфейс |
| zabbix | 10051 | группы всех ВМ, активные агенты |
| elasticsearch | 22 | группа bastion |
| elasticsearch | 9200 | группы web и kibana |
| kibana | 5601 | интернет, чтобы сдать веб-интерфейс |

Исходящий трафик у всех групп разреши. Приватным машинам наружу нужен NAT, иначе не поставятся пакеты.

Проверка: `terraform init` проходит, в git нет ключей (`git status` чистый от `key.json` и tfstate).

## Этап 2. Сеть и бастион

Один VPC. Четыре подсети: `public-a` и `private-a` в зоне `ru-central1-a`, `private-b` в `ru-central1-b`. Для балансировщика нужна публичная подсеть в каждой зоне, где стоят цели, поэтому добавь ещё `public-b` в `ru-central1-b` — её займёт только адрес listener.

NAT-шлюз и таблица маршрутов `0.0.0.0/0` → шлюз. Эту таблицу привяжи к `private-a` и `private-b`.

Security groups создай по таблице выше, отдельные группы: `sg-bastion`, `sg-web`, `sg-zabbix`, `sg-elastic`, `sg-kibana`, `sg-alb`. В правилах ссылайся на другие группы, а не на широкие диапазоны, кроме входа на бастион и веб-интерфейсов, которые надо показать руководителю.

Бастион: публичный IP, группа `sg-bastion`, твой SSH-ключ в metadata. Снаружи открыт только 22.

Проверка: с ноутбука `ssh ubuntu@<публичный IP бастиона>` заходит. С бастиона `curl -I https://mirror.yandex.ru` проходит, значит NAT уже есть и им смогут пользоваться приватные машины.

## Этап 3. Все виртуальные машины и Ansible

Остальные пять машин опиши в Terraform тем же модулем. Образ один на все, например Ubuntu 22.04 LTS. Для веб-пары это обязательное условие: ОС и содержимое совпадают.

У каждой машины:

- `platform_id = "standard-v3"`
- `cores = 2`, `core_fraction = 20`
- `memory = 2` или `4` по таблице
- диск `network-hdd`, 10 ГБ
- `scheduling_policy { preemptible = true }` на время разработки
- `name` и `hostname` равны имени из таблицы
- у `web-a`, `web-b`, `elasticsearch` нет `nat = true`
- у `zabbix` и `kibana` есть публичный IP
- свой security group и своя подсеть

Ansible поставь на бастион и запускай его оттуда. Внутренние имена `*.ru-central1.internal` резолвятся только облачным DNS внутри VPC, поэтому inventory на бастионе работает без IP. Пример `hosts.ini`:

```ini
[web]
web-a.ru-central1.internal
web-b.ru-central1.internal

[zabbix]
zabbix.ru-central1.internal

[elastic]
elasticsearch.ru-central1.internal

[kibana]
kibana.ru-central1.internal

[all:vars]
ansible_user=ubuntu
ansible_ssh_private_key_file=~/.ssh/id_rsa
```

Тот же ключ положи на все машины через metadata Terraform. Общая роль пока только проверяет доступ и ставит базовые пакеты.

Проверка на бастионе: `ansible all -i hosts.ini -m ping` отвечает `pong` по шести внутренним именам. `getent hosts web-a.ru-central1.internal` возвращает внутренний адрес.

## Этап 4. Сайт и балансировщик

Роль `nginx` на группу `web`: пакет nginx, один и тот же каталог статики в `/var/www/html`, конфиг с `root` туда и `listen 80`. В корне обязательно есть `index.html`, потому что healthcheck бьёт в `/` и ждёт HTTP 200.

Балансировщик в Terraform, четыре ресурса по порядку:

1. Target group с двумя целями: внутренний IP и подсеть `web-a` и `web-b`.
2. Backend group: HTTP-бэкенд на эту target group, healthcheck HTTP, путь `/`, порт 80.
3. HTTP router: виртуальный хост, маршрут на путь `/` в эту backend group.
4. Application load balancer: listener HTTP, порт 80, адрес `auto`, по одному адресу в `public-a` и `public-b`. В listener указан созданный router.

Проверка: `curl -v http://<публичный IP балансера>/` отдаёт страницу. Несколько запросов подряд попадают на оба бэкенда: в access.log на каждой ВМ есть записи. Останови nginx на `web-a` и убедись, что сайт открывается с `web-b`, а цель `web-a` в консоли становится unhealthy.

## Этап 5. Zabbix и метрики USE

На ВМ `zabbix` подними сервер, веб и базу. Официальные пакеты Zabbix или docker-compose из официальных образов. Веб повесь на порт, который открыт в `sg-zabbix`. Пароль администратора задай переменной Ansible и в git не коммить: руководителю его отправишь отдельно.

На каждую ВМ, включая сам Zabbix, поставь Zabbix agent 2. Режим активный: агент сам ходит на `zabbix.ru-central1.internal:10051`. В конфиге агента `ServerActive` и `Hostname` равны имени хоста, это же имя заведи в узлах Zabbix.

Дашборд по принципу USE. Минимум такие графики и пороги:

| Ресурс | Utilization | Saturation | Errors | Порог, с которого триггер |
| --- | --- | --- | --- | --- |
| CPU | загрузка, % | load average / число ядер | iowait или steal | load > числа ядер 5 минут, util > 90% |
| RAM | занятая память, % | занятый swap | события OOM в логе | RAM > 90%, swap > 50% |
| Диск | занятое место, % | await, очередь диска | ошибки чтения/записи | место > 85% |
| Сеть | бит/с in и out | очередь интерфейса, drops | ошибки интерфейса | drops или errors > 0 |
| HTTP | запросы/с с nginx `stub_status` | число активных соединений | 5xx из access.log или `nginx.requests` | 5xx > 0 за 5 минут |

`stub_status` включи на веб-серверах на `127.0.0.1:8081`, снаружи он не нужен. Готовые шаблоны Zabbix: Linux by Zabbix agent и Nginx by Zabbix agent. Пороги навесь на графики триггерами, чтобы линия порога была видна.

Проверка: в разделе Monitoring → Hosts все шесть узлов зелёные. На дашборде есть графики CPU, RAM, диск, сеть и HTTP. Останови nginx на одной ВМ и убедись, что триггер HTTP или недоступности веб-порта сработал.

## Этап 6. Логи

Elasticsearch на приватной ВМ, Kibana на публичной. Если пакеты Elastic не скачиваются, бери официальные docker-образы, так и написано в задании. Для одной ноды Elasticsearch: `discovery.type=single-node` и `vm.max_map_count=262144`. Память Java ограничь примерно половиной RAM машины.

Filebeat поставь только на `web-a` и `web-b`. Входы:

- `/var/log/nginx/access.log`
- `/var/log/nginx/error.log`

Выход: `http://elasticsearch.ru-central1.internal:9200`. В Kibana укажи тот же адрес Elasticsearch.

Проверка: с бастиона `curl http://elasticsearch.ru-central1.internal:9200` отвечает JSON с именем кластера. Открой сайт через балансировщик несколько раз. В Kibana → Discover в индексе filebeat есть документы с полями `web-a` и `web-b`, отдельно access и error. Специально запроси несуществующий URL и найди эту строку в `error.log` или `access.log` в Kibana.

## Этап 7. Снимки и сдача

Расписание снимков в Terraform на диски всех шести ВМ: cron раз в сутки, срок жизни снимка 168 часов. Подойдёт `yandex_compute_snapshot_schedule` с `retention_period = "168h"` и списком дисков.

Перед отправкой руководителю:

1. Останови лишнее и переведи ВМ в обычный режим: `preemptible = false`, затем `terraform apply`. Прерываемую машину могут выключить в любой момент в течение суток.
2. Прогони короткий чеклист: сайт по IP балансировщика, Zabbix, Kibana, `ansible all -m ping`, в консоли есть расписание снимков и хотя бы один снимок после ручного запуска.
3. В `docs/` опиши схему, размеры машин, почему Elasticsearch и Zabbix на 4 ГБ, где лежат секреты, как зайти на бастион и дальше по внутренним именам.
4. Доступы к сайту, Zabbix и Kibana отдай руководителю. Пароли в публичный репозиторий не клади. Для приватных вещей приложи команды и вывод: ping Ansible, `curl` балансировщика, ответ Elasticsearch, экран расписания снимков.

Критерии, по которым работу примут: инфраструктура совпадает с заданием, веб-интерфейсы открываются, остальное подтверждено выводом команд, код в GitHub, по тексту видно, какие решения ты принял.

## Дополнительно

Если основной контур уже сдан:

- разнести Zabbix на frontend, server и Managed PostgreSQL из двух узлов;
- заменить две веб-ВМ на Instance Group с минимумом 1 машина на зону и максимумом 3;
- слать в Elasticsearch ещё логи самого Elasticsearch, Kibana и Zabbix;
- включить HTTPS через Certificate Manager, если есть домен.

В минимум это не входит.
