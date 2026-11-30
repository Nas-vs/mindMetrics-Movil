"""
Servicio del motor experto de MindMetrics para el Supabase de la app móvil.

Escucha el canal `motor_pendiente` (pg_notify de los triggers de
`evaluaciones_iniciales` y `encuestas_diarias`) y además hace un barrido
cada MOTOR_BARRIDO_SEG segundos. El trabajo siempre sale de
`motor.pendientes()`: un aviso perdido o repetido no cambia el resultado y
lo que llegue con el servicio apagado se calcula al arrancar.

Por cada pendiente:
    estado = motor.estado_consolidado(usuario_id, fecha)
    r      = agente.classifier.evaluar_desde_evaluacion(estado)
    motor.registrar_resultado(origen, id, nivel, score, estado, version, detalle)

No depende de Django: `agente/` es una copia del paquete de reglas del repo
web (Mindmetrics-dev/mindMetrics, backend/agente). Ver LEEME.md.

Variables de entorno:
    MOTOR_DB_URL        cadena de conexión directa (no pooler en modo
                        transacción: ahí no llegan los NOTIFY).
    MOTOR_BARRIDO_SEG   segundos entre barridos (por defecto 60).
    MOTOR_UNA_VEZ=1     procesa lo pendiente y termina (útil en pruebas).
"""

from __future__ import annotations

import dataclasses
import hashlib
import json
import logging
import os
import signal
import sys
import time
from pathlib import Path

import psycopg
from psycopg.types.json import Jsonb

from agente.classifier import evaluar_desde_evaluacion

DB_URL = os.environ.get(
    "MOTOR_DB_URL",
    "postgresql://motor_servicio_local:motor_local@127.0.0.1:54322/postgres",
)
BARRIDO_SEG = float(os.environ.get("MOTOR_BARRIDO_SEG", "60"))
CANAL = "motor_pendiente"

log = logging.getLogger("mindmetrics.motor")
log_riesgo = logging.getLogger("mindmetrics.riesgo")

_detener = False


def version_motor() -> str:
    """Huella del código de agente/: si cambia una regla, cambia la versión."""
    h = hashlib.sha256()
    carpeta = Path(__file__).resolve().parent / "agente"
    for archivo in sorted(carpeta.glob("*.py")):
        h.update(archivo.name.encode())
        h.update(archivo.read_bytes())
    return "agente-" + h.hexdigest()[:12]


VERSION = version_motor()


def _serializable(obj):
    # rules.py devuelve dataclasses (ResultadoRegla); el resto, a texto.
    if dataclasses.is_dataclass(obj) and not isinstance(obj, type):
        return dataclasses.asdict(obj)
    if isinstance(obj, (set, frozenset)):
        return sorted(obj)
    return str(obj)


def _a_json(valor):
    """El detalle del clasificador trae dataclasses y tuplas: lo deja JSON puro."""
    return json.loads(json.dumps(valor, default=_serializable))


def procesar_pendientes(conn: psycopg.Connection) -> int:
    """Calcula todo lo que devuelva motor.pendientes(). Devuelve cuántos guardó."""
    with conn.cursor() as cur:
        cur.execute("select origen, id, usuario_id, fecha from motor.pendientes()")
        pendientes = cur.fetchall()

    guardados = 0
    for origen, id_, usuario_id, fecha in pendientes:
        try:
            with conn.transaction():
                with conn.cursor() as cur:
                    cur.execute(
                        "select motor.estado_consolidado(%s, %s)", (usuario_id, fecha)
                    )
                    estado = cur.fetchone()[0]
                    r = evaluar_desde_evaluacion(estado)
                    nivel = int(r["nivel_riesgo"])
                    cur.execute(
                        "select motor.registrar_resultado("
                        "%s::text, %s::uuid, %s::int, %s::numeric, %s::jsonb, %s::text, %s::jsonb)",
                        (
                            origen,
                            id_,
                            nivel,
                            r["score_final"],
                            Jsonb(estado),
                            VERSION,
                            Jsonb(_a_json(r)),
                        ),
                    )
            guardados += 1
            log.info("%s %s → nivel %s (%s)", origen, id_, nivel, r.get("etiqueta"))
            if nivel >= 4:
                log_riesgo.warning(
                    "ALERTA RIESGO usuario=%s nivel=%s origen=%s", usuario_id, nivel, origen
                )
        except Exception:  # una fila mala no detiene a las demás
            log.exception("No se pudo calcular %s %s", origen, id_)
    return guardados


def ciclo(conn: psycopg.Connection) -> None:
    """LISTEN + barrido. Sale con excepción si se cae la conexión."""
    conn.execute(f"listen {CANAL}")
    log.info("Motor %s conectado a Supabase; escuchando '%s'", VERSION, CANAL)
    procesar_pendientes(conn)
    ultimo_barrido = time.monotonic()

    while not _detener:
        espera = max(0.5, BARRIDO_SEG - (time.monotonic() - ultimo_barrido))
        avisos = 0
        for _ in conn.notifies(timeout=espera, stop_after=1):
            avisos += 1
        if avisos:
            # Deja pasar un instante por si llegan varios avisos seguidos.
            for _ in conn.notifies(timeout=0.2):
                pass
        procesar_pendientes(conn)
        ultimo_barrido = time.monotonic()


def _salir(*_):
    global _detener
    _detener = True


def main() -> int:
    logging.basicConfig(
        level=os.environ.get("MOTOR_LOG", "INFO"),
        format="%(asctime)s %(levelname)s %(name)s: %(message)s",
    )
    signal.signal(signal.SIGTERM, _salir)
    signal.signal(signal.SIGINT, _salir)

    if os.environ.get("MOTOR_UNA_VEZ") == "1":
        with psycopg.connect(DB_URL, autocommit=True) as conn:
            n = procesar_pendientes(conn)
        log.info("Una pasada: %s resultados guardados", n)
        return 0

    espera = 2.0
    while not _detener:
        try:
            with psycopg.connect(DB_URL, autocommit=True, connect_timeout=5) as conn:
                espera = 2.0
                ciclo(conn)
        except psycopg.OperationalError as e:
            # Supabase apagado, reiniciado o `db reset`: reintenta sin límite.
            log.warning(
                "Sin conexión a Supabase (%s). Reintento en %.0f s",
                str(e).strip().splitlines()[0] if str(e).strip() else type(e).__name__,
                espera,
            )
            for _ in range(int(espera * 10)):
                if _detener:
                    break
                time.sleep(0.1)
            espera = min(espera * 2, 30.0)
    log.info("Motor detenido")
    return 0


if __name__ == "__main__":
    sys.exit(main())
