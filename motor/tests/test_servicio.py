"""
Pruebas del servicio del motor.

    cd motor && python -m pytest -q

La de integración corre solo si se define MOTOR_DB_URL_PRUEBAS (por ejemplo
el Supabase local recién reseteado) y deja un nivel calculado para cada
evaluación o encuesta pendiente.
"""
import json
import os
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import servicio  # noqa: E402
from agente.classifier import evaluar_desde_evaluacion  # noqa: E402

ESTADO_ALTO = {
    "edad": 22, "genero": "femenino", "estado_relacion": "soltero",
    "situacion_trabajo": "estudiante", "hr_sueno": 5, "hr_trabajo": 45,
    "hr_pantalla": 9, "hr_act_fis": 0, "estres_laboral": 9,
    "estres_academico": 9, "satisfaccion_laboral": 2, "cambio_emocional": 8,
    "uso_sustancias": True, "diagnostico_previo": True,
    "historial_panico": True, "historial_familiar": True,
    "dificultad_concentra": "frecuente", "tratamiento_previo": "abandono",
    "apoyo_percibido": "nulo",
}
ESTADO_BAJO = {
    "edad": 30, "genero": "masculino", "estado_relacion": "casado",
    "situacion_trabajo": "empleado tiempo completo", "hr_sueno": 8,
    "hr_trabajo": 40, "hr_pantalla": 3, "hr_act_fis": 5,
    "estres_laboral": 3, "estres_academico": 2, "satisfaccion_laboral": 8,
    "cambio_emocional": 2, "uso_sustancias": False,
    "diagnostico_previo": False, "historial_panico": False,
    "historial_familiar": False, "dificultad_concentra": "ninguno",
    "tratamiento_previo": "ninguno", "apoyo_percibido": "excelente",
}


def test_version_estable_y_con_prefijo():
    assert servicio.version_motor() == servicio.version_motor()
    assert servicio.VERSION.startswith("agente-")


def test_detalle_se_puede_guardar_como_json():
    r = evaluar_desde_evaluacion(ESTADO_ALTO)
    limpio = servicio._a_json(r)
    json.dumps(limpio)  # no lanza
    assert limpio["nivel_riesgo"] == r["nivel_riesgo"]


def test_extremos_del_motor():
    assert evaluar_desde_evaluacion(ESTADO_ALTO)["nivel_riesgo"] >= 4
    assert evaluar_desde_evaluacion(ESTADO_BAJO)["nivel_riesgo"] <= 2


@pytest.mark.skipif(
    not os.environ.get("MOTOR_DB_URL_PRUEBAS"),
    reason="define MOTOR_DB_URL_PRUEBAS para probar contra Supabase",
)
def test_integracion_no_deja_pendientes():
    import psycopg

    with psycopg.connect(os.environ["MOTOR_DB_URL_PRUEBAS"], autocommit=True) as conn:
        servicio.procesar_pendientes(conn)
        quedan = conn.execute("select count(*) from motor.pendientes()").fetchone()[0]
    assert quedan == 0
