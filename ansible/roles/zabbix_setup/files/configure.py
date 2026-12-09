#!/usr/bin/env python3
"""Узлы, пороги USE и дашборд в Zabbix. Повторный запуск ничего не дублирует."""

import json
import os
import sys
import urllib.error
import urllib.request

URL = os.environ.get(
    "ZABBIX_API_URL", "http://zabbix-web.ru-central1.internal/api_jsonrpc.php"
)
PASSWORD = os.environ.get("ZABBIX_ADMIN_PASSWORD", "")
WEB = {item.strip() for item in os.environ.get("ZABBIX_WEB_HOSTS", "web-a,web-b").split(",") if item.strip()}
HOSTS = ["bastion", *sorted(WEB), "zabbix", "zabbix-web", "elasticsearch", "kibana"]
CORES = 2

MACROS = [
    ("{$CPU.UTIL.CRIT}", "90"),
    ("{$LOAD_AVG_PER_CPU.MAX.WARN}", "1"),
    ("{$MEMORY.UTIL.MAX}", "90"),
    ("{$VFS.FS.PUSED.MAX.CRIT}", "85"),
    ("{$SWAP.PFREE.MIN.WARN}", "50"),
]
NGINX_MACROS = [
    ("{$NGINX.STUB_STATUS.SCHEME}", "http"),
    ("{$NGINX.STUB_STATUS.HOST}", "127.0.0.1"),
    ("{$NGINX.STUB_STATUS.PORT}", "8081"),
    ("{$NGINX.STUB_STATUS.PATH}", "basic_status"),
]

# type 7 — агент в активном режиме, value_type 0 float, 3 unsigned.
ITEMS = [
    ("USE: CPU %", "system.cpu.util", 0, "%"),
    ("USE: load average", "system.cpu.load[all,avg1]", 0, ""),
    ("USE: iowait %", "system.cpu.util[,iowait]", 0, "%"),
    ("USE: RAM %", "vm.memory.size[pused]", 0, "%"),
    ("USE: swap %", "system.swap.size[,pused]", 0, "%"),
    ("USE: disk %", "vfs.fs.size[/,pused]", 0, "%"),
    ("USE: net in", "net.if.in[eth0]", 3, "B"),
    ("USE: net out", "net.if.out[eth0]", 3, "B"),
    ("USE: net drops in", "net.if.in[eth0,dropped]", 3, ""),
    ("USE: net errors in", "net.if.in[eth0,errors]", 3, ""),
    ("USE: disk await", "diplom.disk.await", 0, "ms"),
    ("USE: disk queue", "diplom.disk.queue", 3, ""),
    ("USE: disk errors", "diplom.disk.errors", 3, ""),
    ("USE: OOM", "diplom.kernel.oom", 3, ""),
]
WEB_ITEMS = [
    ("USE: HTTP порт 80", "net.tcp.service[http,,80]", 3, ""),
    ("USE: nginx 5xx за 5 минут", "nginx.http.5xx", 3, ""),
    ("USE: nginx active", "diplom.nginx.active", 3, ""),
    ("USE: nginx requests/s", "diplom.nginx.requests", 0, "rps"),
]

GRAPHS = [
    ("USE CPU", ["system.cpu.util", "system.cpu.load[all,avg1]", "system.cpu.util[,iowait]"]),
    ("USE RAM", ["vm.memory.size[pused]", "system.swap.size[,pused]"]),
    ("USE disk", ["vfs.fs.size[/,pused]"]),
    ("USE disk saturation", ["diplom.disk.await", "diplom.disk.queue"]),
    ("USE disk errors", ["diplom.disk.errors"]),
    ("USE OOM", ["diplom.kernel.oom"]),
    ("USE network", ["net.if.in[eth0]", "net.if.out[eth0]"]),
    ("USE network errors", ["net.if.in[eth0,dropped]", "net.if.in[eth0,errors]"]),
]
WEB_GRAPHS = [
    ("USE HTTP", ["net.tcp.service[http,,80]", "nginx.http.5xx", "diplom.nginx.active", "diplom.nginx.requests"]),
]

COLORS = ["1f77b4", "ff7f0e", "2ca02c", "d62728"]
_REQUEST_ID = 0


class ApiError(RuntimeError):
    pass


def rpc(method, params, token=None):
    global _REQUEST_ID
    _REQUEST_ID += 1
    body = {"jsonrpc": "2.0", "method": method, "params": params, "id": _REQUEST_ID}
    if token:
        body["auth"] = token
    data = json.dumps(body).encode()
    request = urllib.request.Request(
        URL, data=data, headers={"Content-Type": "application/json-rpc"}
    )
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            payload = json.loads(response.read().decode())
    except urllib.error.URLError as exc:
        raise ApiError(f"{method}: {exc}") from exc
    if "error" in payload:
        raise ApiError(f"{method}: {payload['error']}")
    return payload["result"]


def login(password):
    return rpc("user.login", {"username": "Admin", "password": password})


def ensure_password():
    try:
        return login(PASSWORD)
    except ApiError as exc:
        text = str(exc).lower()
        if "blocked" in text:
            raise
        if "incorrect" not in text and "invalid" not in text and "password" not in text:
            raise
    token = login("zabbix")
    users = rpc("user.get", {"filter": {"username": ["Admin"]}}, token)
    if not users:
        raise ApiError("пользователь Admin не найден")
    rpc(
        "user.update",
        {
            "userid": users[0]["userid"],
            "current_passwd": "zabbix",
            "passwd": PASSWORD,
        },
        token,
    )
    print("пароль Admin заменён")
    return login(PASSWORD)


def ensure_group(token):
    found = rpc("hostgroup.get", {"filter": {"name": ["Diplom"]}}, token)
    if found:
        return found[0]["groupid"]
    created = rpc("hostgroup.create", {"name": "Diplom"}, token)
    return created["groupids"][0]


def drop_stale_hosts(token, groupid):
    found = rpc("host.get", {"groupids": [groupid], "output": ["hostid", "host"]}, token)
    stale = [item["hostid"] for item in found if item["host"] not in HOSTS]
    if not stale:
        return
    rpc("host.delete", stale, token)
    for item in found:
        if item["host"] not in HOSTS:
            print(f"удалён узел {item['host']}")


def template_id(token, name):
    found = rpc("template.get", {"filter": {"host": [name]}}, token)
    if not found:
        found = rpc("template.get", {"filter": {"name": [name]}}, token)
    if not found:
        raise ApiError(f"нет шаблона {name}")
    return found[0]["templateid"]


def ensure_host(token, name, groupid, templates, macros):
    dns = f"{name}.ru-central1.internal"
    found = rpc("host.get", {"filter": {"host": [name]}}, token)
    payload = {
        "groups": [{"groupid": groupid}],
        "templates": [{"templateid": item} for item in templates],
        "macros": [{"macro": macro, "value": value} for macro, value in macros],
    }
    if found:
        payload["hostid"] = found[0]["hostid"]
        rpc("host.update", payload, token)
        return found[0]["hostid"]
    payload.update(
        {
            "host": name,
            "name": name,
            "interfaces": [
                {
                    "type": 1,
                    "main": 1,
                    "useip": 0,
                    "dns": dns,
                    "ip": "127.0.0.1",
                    "port": "10050",
                }
            ],
        }
    )
    created = rpc("host.create", payload, token)
    return created["hostids"][0]


def item_id(token, hostid, key):
    found = rpc("item.get", {"hostids": hostid, "filter": {"key_": [key]}}, token)
    return found[0]["itemid"] if found else None


def ensure_item(token, hostid, name, key, value_type, units):
    existing = item_id(token, hostid, key)
    if existing:
        if key == "diplom.nginx.requests":
            rpc(
                "item.update",
                {
                    "itemid": existing,
                    "preprocessing": [{"type": "10", "params": "", "error_handler": "0"}],
                },
                token,
            )
        return existing
    payload = {
        "hostid": hostid,
        "name": name,
        "key_": key,
        "type": 7,
        "value_type": value_type,
        "units": units,
        "delay": "30s",
        "history": "7d",
        "trends": "30d",
    }
    if key == "diplom.nginx.requests":
        payload["preprocessing"] = [{"type": "10", "params": "", "error_handler": "0"}]
    created = rpc("item.create", payload, token)
    return created["itemids"][0]


def ensure_trigger_by_hostid(token, hostid, host, description, expression):
    found = rpc(
        "trigger.get",
        {"hostids": [hostid], "filter": {"description": [description]}},
        token,
    )
    if found:
        rpc(
            "trigger.update",
            {"triggerid": found[0]["triggerid"], "expression": expression},
            token,
        )
        return
    rpc(
        "trigger.create",
        {
            "description": description,
            "expression": expression,
            "priority": 4,
        },
        token,
    )
    print(f"триггер {host}: {description}")


def graph_items(token, hostid, name, keys):
    gitems = []
    for index, key in enumerate(keys):
        current = item_id(token, hostid, key)
        if current is None:
            print(f"нет элемента {key}, график {name} пропущен", file=sys.stderr)
            return None
        gitems.append(
            {
                "itemid": current,
                "color": COLORS[index % len(COLORS)],
                "drawtype": 0,
                "sortorder": index,
            }
        )
    return gitems


def ensure_graph(token, hostid, name, keys):
    gitems = graph_items(token, hostid, name, keys)
    if gitems is None:
        return None
    found = rpc("graph.get", {"hostids": [hostid], "filter": {"name": [name]}}, token)
    if found:
        rpc("graph.update", {"graphid": found[0]["graphid"], "gitems": gitems}, token)
        return found[0]["graphid"]
    created = rpc(
        "graph.create",
        {"name": name, "width": 900, "height": 200, "gitems": gitems},
        token,
    )
    return created["graphids"][0]


def triggers_for(host):
    load = f"min(/{host}/system.cpu.load[all,avg1],5m)>{CORES}"
    cpu = f"min(/{host}/system.cpu.util,5m)>90"
    ram = f"min(/{host}/vm.memory.size[pused],5m)>90"
    swap = f"min(/{host}/system.swap.size[,pused],5m)>50"
    disk = f"min(/{host}/vfs.fs.size[/,pused],5m)>85"
    drops = (
        f"change(/{host}/net.if.in[eth0,dropped])>0"
        f" or change(/{host}/net.if.in[eth0,errors])>0"
    )
    rows = [
        (f"USE: load выше числа ядер на {host}", load),
        (f"USE: CPU выше 90% на {host}", cpu),
        (f"USE: RAM выше 90% на {host}", ram),
        (f"USE: swap выше 50% на {host}", swap),
        (f"USE: диск занят больше чем на 85% на {host}", disk),
        (f"USE: дропы или ошибки сети на {host}", drops),
        (f"USE: ожидание диска больше 100 мс на {host}", f"min(/{host}/diplom.disk.await,5m)>100"),
        (f"USE: ошибки диска на {host}", f"change(/{host}/diplom.disk.errors)>0"),
        (f"USE: OOM на {host}", f"last(/{host}/diplom.kernel.oom)>0"),
    ]
    if host in WEB:
        rows.append(
            (
                f"USE: HTTP недоступен на {host}",
                f"max(/{host}/net.tcp.service[http,,80],3m)=0",
            )
        )
        rows.append(
            (
                f"USE: nginx отдал 5xx на {host}",
                f"last(/{host}/nginx.http.5xx)>0",
            )
        )
        rows.append(
            (
                f"USE: много активных соединений nginx на {host}",
                f"min(/{host}/diplom.nginx.active,5m)>100",
            )
        )
    return rows


def ensure_dashboard(token, pages):
    found = rpc("dashboard.get", {"filter": {"name": ["USE"]}}, token)
    if found:
        rpc(
            "dashboard.update",
            {"dashboardid": found[0]["dashboardid"], "pages": pages},
            token,
        )
        print("дашборд USE обновлён")
        return
    rpc("dashboard.create", {"name": "USE", "pages": pages}, token)
    print("дашборд USE создан")


def main():
    if len(PASSWORD) < 9:
        print("ZABBIX_ADMIN_PASSWORD короче 9 символов", file=sys.stderr)
        return 1
    token = ensure_password()
    groupid = ensure_group(token)
    drop_stale_hosts(token, groupid)
    linux = template_id(token, "Linux by Zabbix agent active")
    try:
        nginx = template_id(token, "Nginx by Zabbix agent active")
    except ApiError as exc:
        print(exc, file=sys.stderr)
        nginx = None

    hostids = {}
    for name in HOSTS:
        templates = [linux]
        macros = list(MACROS)
        if name in WEB and nginx:
            templates.append(nginx)
            macros.extend(NGINX_MACROS)
        hostids[name] = ensure_host(token, name, groupid, templates, macros)
        print(f"узел {name}")

    for name, hostid in hostids.items():
        for title, key, value_type, units in ITEMS:
            ensure_item(token, hostid, title, key, value_type, units)
        if name in WEB:
            for title, key, value_type, units in WEB_ITEMS:
                ensure_item(token, hostid, title, key, value_type, units)
        for description, expression in triggers_for(name):
            ensure_trigger_by_hostid(token, hostid, name, description, expression)

    pages = []
    widgets = []
    column = 0
    row = 0
    page_no = 1
    for name, hostid in hostids.items():
        graphs = list(GRAPHS)
        if name in WEB:
            graphs.extend(WEB_GRAPHS)
        for title, keys in graphs:
            graphid = ensure_graph(token, hostid, f"{title} {name}", keys)
            if graphid is None:
                continue
            if row >= 60:
                pages.append({"name": f"USE {page_no}", "widgets": widgets})
                widgets = []
                column = 0
                row = 0
                page_no += 1
            widgets.append(
                {
                    "type": "graph",
                    "name": f"{title} {name}",
                    "x": column * 36,
                    "y": row,
                    "width": 36,
                    "height": 4,
                    "fields": [{"type": 6, "name": "graphid", "value": graphid}],
                }
            )
            column += 1
            if column == 2:
                column = 0
                row += 4
    if widgets:
        pages.append({"name": f"USE {page_no}", "widgets": widgets})
    ensure_dashboard(token, pages)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except ApiError as exc:
        print(exc, file=sys.stderr)
        sys.exit(1)
