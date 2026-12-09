#!/usr/bin/env python3
"""Передаёт TCP 80 и 443 на балансировщик, не расшифровывая TLS.

Адрес 89.169.147.8 с части сетей не возвращает ответ. Этот прокси
слушает адрес, с которого ответ доходит, и отдаёт тот же сертификат
балансировщика: клиентский TLS проходит насквозь.
"""

import asyncio
import signal

BALANCER = "89.169.147.8"
PORTS = (80, 443)


async def pipe(reader, writer):
    try:
        while True:
            chunk = await reader.read(65536)
            if not chunk:
                break
            writer.write(chunk)
            await writer.drain()
    except (ConnectionError, asyncio.CancelledError, TimeoutError):
        pass
    finally:
        writer.close()
        try:
            await writer.wait_closed()
        except (ConnectionError, TimeoutError):
            pass


def handler(port):
    async def handle(client_reader, client_writer):
        try:
            remote_reader, remote_writer = await asyncio.wait_for(
                asyncio.open_connection(BALANCER, port),
                timeout=10,
            )
        except (OSError, asyncio.TimeoutError):
            client_writer.close()
            return
        await asyncio.gather(
            pipe(client_reader, remote_writer),
            pipe(remote_reader, client_writer),
        )

    return handle


async def main():
    servers = []
    for port in PORTS:
        servers.append(await asyncio.start_server(handler(port), "0.0.0.0", port))
    stop = asyncio.get_running_loop().create_future()

    def request_stop(*_args):
        if not stop.done():
            stop.set_result(None)

    for sig in (signal.SIGTERM, signal.SIGINT):
        asyncio.get_running_loop().add_signal_handler(sig, request_stop)
    await stop
    for server in servers:
        server.close()
        await server.wait_closed()


if __name__ == "__main__":
    asyncio.run(main())
