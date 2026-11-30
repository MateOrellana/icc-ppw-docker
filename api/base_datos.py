"""Conexión y esquema PostgreSQL para pedidos persistentes.

En ejecución con Docker, DB_HOST habilita el backend PostgreSQL. Si no se
define (por ejemplo, al correr la suite unitaria existente), el almacén
mantiene el backend en memoria usado por la práctica anterior.
"""

from __future__ import annotations

import os


def postgres_configurado() -> bool:
    """Indica si la aplicación debe usar PostgreSQL como almacén."""
    return bool(os.getenv("DB_HOST", "").strip())


def conectar():
    """Abre una conexión PostgreSQL con parámetros de entorno."""
    import psycopg
    from psycopg.rows import dict_row

    return psycopg.connect(
        host=os.environ["DB_HOST"],
        port=int(os.getenv("DB_PORT", "5432")),
        dbname=os.environ["DB_NAME"],
        user=os.environ["DB_USER"],
        password=os.environ["DB_PASSWORD"],
        connect_timeout=int(os.getenv("DB_CONNECT_TIMEOUT_SECONDS", "5")),
        row_factory=dict_row,
    )


def inicializar_esquema() -> None:
    """Crea las tablas e índices si aún no existen; es seguro repetirlo."""
    if not postgres_configurado():
        return

    with conectar() as conexion:
        conexion.execute(
            """
            CREATE TABLE IF NOT EXISTS pedidos (
                pedido_id UUID PRIMARY KEY,
                clave_idempotencia TEXT NOT NULL UNIQUE,
                huella_solicitud CHAR(64) NOT NULL,
                estudiante_id VARCHAR(50) NOT NULL,
                estado VARCHAR(32) NOT NULL,
                items JSONB NOT NULL,
                total NUMERIC(10, 2) NOT NULL CHECK (total >= 0),
                moneda CHAR(3) NOT NULL,
                observaciones VARCHAR(300),
                creado_en TIMESTAMPTZ NOT NULL,
                actualizado_en TIMESTAMPTZ NOT NULL
            )
            """
        )
        conexion.execute(
            """
            CREATE INDEX IF NOT EXISTS idx_pedidos_creado_en
            ON pedidos (creado_en)
            """
        )


def comprobar_conexion() -> bool:
    """Comprueba PostgreSQL para el healthcheck de la API."""
    if not postgres_configurado():
        return True
    try:
        with conectar() as conexion:
            conexion.execute("SELECT 1")
        return True
    except Exception:
        return False
