"""Sample microservices that the troubleshooting agent investigates.

One image, several roles selected by SERVICE_ROLE:
  storefront  - public entry point, reaches checkout-api through the nginx sidecar
  checkout    - business logic, writes orders to Postgres
  worker      - background consumer, marks orders as paid (see worker.py)

Fault endpoints are intentionally included so incidents can be injected:
  POST /fault/oom?mb=200      allocate and retain memory
  POST /fault/leak?mb=50      retain memory in 1 MiB chunks
  POST /fault/cpu?seconds=10  burn CPU
"""

from __future__ import annotations

import os
import time
from typing import Any

import httpx
import psycopg
from fastapi import FastAPI, HTTPException, Response
from prometheus_client import CONTENT_TYPE_LATEST, Counter, generate_latest

ROLE = os.getenv("SERVICE_ROLE", "checkout")
CHECKOUT_URL = os.getenv("CHECKOUT_URL", "http://checkout-api:8000")
DB_HOST = os.getenv("DB_HOST", "orders-db")
DB_PORT = int(os.getenv("DB_PORT", "5432"))
DB_NAME = os.getenv("DB_NAME", "orders")
DB_USER = os.getenv("DB_USER", "orders")
DB_PASSWORD = os.getenv("DB_PASSWORD", "orders")

if os.getenv("APP_REVISION") == "broken":
    raise RuntimeError("deliberate startup failure (broken image revision)")

app = FastAPI(title=f"devops-agent sample ({ROLE})")
CHECKOUTS = Counter("app_checkouts_total", "Checkout attempts", ["role", "result"])
_retained: list[bytes] = []


def db_connect() -> psycopg.Connection:
    return psycopg.connect(
        host=DB_HOST,
        port=DB_PORT,
        dbname=DB_NAME,
        user=DB_USER,
        password=DB_PASSWORD,
        connect_timeout=3,
    )


@app.get("/healthz")
def healthz() -> dict[str, str]:
    return {"status": "ok", "role": ROLE}


@app.get("/readyz")
def readyz(response: Response) -> dict[str, str]:
    try:
        with db_connect() as conn, conn.cursor() as cur:
            cur.execute("SELECT 1")
    except Exception as exc:  # noqa: BLE001 - surfaced to the caller
        response.status_code = 503
        return {"status": "not ready", "error": str(exc)}
    return {"status": "ready", "role": ROLE}


@app.get("/metrics")
def metrics() -> Response:
    return Response(generate_latest(), media_type=CONTENT_TYPE_LATEST)


@app.get("/")
def index() -> dict[str, Any]:
    if ROLE == "storefront":
        return {"service": "storefront", "checkout_url": CHECKOUT_URL}
    return {"service": ROLE}


@app.post("/checkout")
def checkout() -> dict[str, Any]:
    if ROLE == "storefront":
        try:
            resp = httpx.post(f"{CHECKOUT_URL}/checkout", timeout=5)
            resp.raise_for_status()
        except Exception as exc:  # noqa: BLE001
            CHECKOUTS.labels(role=ROLE, result="upstream_error").inc()
            raise HTTPException(status_code=502, detail=f"checkout-api unavailable: {exc}")
        CHECKOUTS.labels(role=ROLE, result="ok").inc()
        return resp.json()

    try:
        with db_connect() as conn, conn.cursor() as cur:
            cur.execute("INSERT INTO orders (status) VALUES ('pending') RETURNING id")
            order_id = cur.fetchone()[0]
    except Exception as exc:  # noqa: BLE001
        CHECKOUTS.labels(role=ROLE, result="db_error").inc()
        raise HTTPException(status_code=500, detail=f"database error: {exc}")
    CHECKOUTS.labels(role=ROLE, result="ok").inc()
    return {"order_id": order_id, "status": "pending"}


@app.get("/orders")
def orders() -> list[dict[str, Any]]:
    try:
        with db_connect() as conn, conn.cursor() as cur:
            cur.execute("SELECT id, status FROM orders ORDER BY id DESC LIMIT 20")
            return [{"id": row[0], "status": row[1]} for row in cur.fetchall()]
    except Exception as exc:  # noqa: BLE001
        raise HTTPException(status_code=500, detail=f"database error: {exc}")


@app.post("/fault/oom")
def fault_oom(mb: int = 200) -> dict[str, int]:
    _retained.append(b"x" * mb * 1024 * 1024)
    return {"allocated_mb": mb}


@app.post("/fault/leak")
def fault_leak(mb: int = 50) -> dict[str, int]:
    for _ in range(mb):
        _retained.append(b"y" * 1024 * 1024)
    return {"leaked_mb": mb}


@app.post("/fault/cpu")
def fault_cpu(seconds: int = 10) -> dict[str, int]:
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        pass
    return {"busy_seconds": seconds}
