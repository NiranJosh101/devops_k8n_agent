"""Background order consumer for the sample app.

Marks the oldest pending order as paid and serves a tiny health endpoint on
port 8001 for Kubernetes probes.
"""

from __future__ import annotations

import os
import threading
import time
from http.server import BaseHTTPRequestHandler, HTTPServer

import psycopg

DB_HOST = os.getenv("DB_HOST", "orders-db")
DB_PORT = int(os.getenv("DB_PORT", "5432"))
DB_NAME = os.getenv("DB_NAME", "orders")
DB_USER = os.getenv("DB_USER", "orders")
DB_PASSWORD = os.getenv("DB_PASSWORD", "orders")


class HealthHandler(BaseHTTPRequestHandler):
    def do_GET(self) -> None:  # noqa: N802 - stdlib API
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b"ok")

    def log_message(self, *args: object) -> None:
        pass


def serve_health() -> None:
    HTTPServer(("0.0.0.0", 8001), HealthHandler).serve_forever()


def connect() -> psycopg.Connection:
    return psycopg.connect(
        host=DB_HOST,
        port=DB_PORT,
        dbname=DB_NAME,
        user=DB_USER,
        password=DB_PASSWORD,
        connect_timeout=3,
    )


def main() -> None:
    threading.Thread(target=serve_health, daemon=True).start()
    while True:
        try:
            with connect() as conn, conn.cursor() as cur:
                cur.execute(
                    "UPDATE orders SET status = 'paid' "
                    "WHERE id = (SELECT id FROM orders WHERE status = 'pending' "
                    "ORDER BY id LIMIT 1) RETURNING id"
                )
                row = cur.fetchone()
                if row:
                    print(f"paid order {row[0]}", flush=True)
        except Exception as exc:  # noqa: BLE001 - keep the worker alive
            print(f"worker error: {exc}", flush=True)
        time.sleep(3)


if __name__ == "__main__":
    main()
