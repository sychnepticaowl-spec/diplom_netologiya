# Диплом

Проверено 9 декабря 2026. Каталог `b1gre29rvrbca360cl6r`, облако `b1g8bd31s8r4d37smj6l`. Машины обычные, не прерываемые.

Сайт на двух nginx в зонах a и d за балансировщиком. Zabbix: сервер, фронтенд и Managed PostgreSQL. Логи nginx, Elasticsearch, Kibana и Zabbix идут в Elasticsearch. Снаружи HTTPS.

## Доступ

- Сайт: https://sychdpzabbix.ru и https://www.sychdpzabbix.ru
- Zabbix: https://zabbix.sychdpzabbix.ru, логин `Admin`, пароль отправлен отдельно
- Kibana: https://kibana.sychdpzabbix.ru, без пароля
- Бастион: `ssh -i ~/.ssh/id_ed25519 -p 443 ubuntu@89.169.151.192`

Имена сайта указывают на `217.198.169.236`. Там прокси передаёт TCP на балансировщик `89.169.147.8`. CNAME `_acme-challenge` не менять.

## Машины

Платформа `standard-v3`, 2 ядра, доля 20%. Бастион и веб — 2 ГБ. Zabbix, Elasticsearch и Kibana — 4 ГБ: на 2 ГБ эти сервисы не держатся. Фронтенд Zabbix — 2 ГБ.

| Имя | Зона | Снаружи |
| --- | --- | --- |
| bastion | a | `89.169.151.192` |
| web-ru-central1-a-1 | a | нет |
| web-ru-central1-d-1 | d | нет |
| zabbix | d | сервер, порт 10051 |
| zabbix-web | e | `217.198.171.134` |
| elasticsearch | e | нет, кластер `diplom` |
| kibana | e | `217.198.169.236` |

## Почему не как в методичке

- Зоны b нет: квоты там нулевые. Машины стоят в a, d и e.
- Две веб-ВМ заменены Instance Group из двух машин. Автомасштаб по CPU недоступен: он требует долю ядра 100%.
- Диски веба и фронтенда — SSD. Квота HDD, 20 ГБ на зону, уже занята.
- Снимки `daily`, cron `30 1 * * *`, хранение 168 часов. Ручной снимок `diplom-manual` готов.

## Проверено

С бастиона `ansible all -m ping` отвечает по всем семи именам. Сайт отдаёт 200 с обеих машин. Остановка nginx на одной оставляет сайт на второй, триггер HTTP в Zabbix срабатывает. Семь узлов Zabbix доступны, дашборд USE есть. В Kibana есть логи обеих веб-машин и строка `missing-page`.
