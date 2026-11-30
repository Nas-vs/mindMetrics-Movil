# Motor experto de MindMetrics (app móvil)

Calcula el nivel de riesgo (1–5) de la evaluación inicial y de cada encuesta diaria, y lo guarda en `niveles_riesgo`. Sin este servicio la pantalla de resultado se queda en "calculando".

## Puesta en marcha (una sola vez por PC)

Requisitos: Docker y el Supabase local creado con `supabase start`.

```bash
# en la raíz del repo, con Supabase arriba
docker compose up -d --build motor
docker logs -f mindmetrics-motor      # debe decir "conectado a Supabase"
```

Después no hay que volver a hacer nada:

- `restart: unless-stopped` hace que el contenedor arranque solo cada vez que arranca Docker.
- Si Supabase todavía no está arriba, o se hace `supabase stop/start` o `db reset`, el servicio reintenta la conexión sin límite (2 s, 4 s … hasta 30 s).
- Lo que llegó mientras estaba apagado se calcula al reconectar.

| Comando | Para qué |
|---|---|
| `docker logs -f mindmetrics-motor` | Ver qué está calculando |
| `docker compose restart motor` | Reiniciarlo |
| `docker compose up -d --build motor` | Reconstruirlo después de cambiar `agente/` o `servicio.py` |
| `docker compose stop motor` | Apagarlo (no vuelve a arrancar hasta `up` o `start`) |

## Cómo funciona

```
App ─insert─▶ evaluaciones_iniciales / encuestas_diarias
                     │ trigger → pg_notify('motor_pendiente')
                     ▼
servicio.py  LISTEN motor_pendiente + barrido cada 60 s
   para cada fila de motor.pendientes():
     estado = motor.estado_consolidado(usuario_id, fecha)
     r      = agente.classifier.evaluar_desde_evaluacion(estado)
     motor.registrar_resultado(origen, id, nivel, score, estado, version, r)
                     ▼
App ◀─select─ niveles_riesgo / estado_cuestionarios()
```

- El resultado llega en menos de un segundo después del `insert`.
- Se conecta con el usuario `motor_servicio_local` que crea `supabase/seed.sql`. Ese usuario solo puede ejecutar las tres funciones del esquema `motor`.
- Un nivel 4 o 5 deja en el log la línea `ALERTA RIESGO`, igual que la web.

## `agente/`: copia de las reglas de la web

`agente/` es una copia de `backend/agente/` del repo web [Mindmetrics-dev/mindMetrics](https://github.com/Mindmetrics-dev/mindMetrics) (rama `main`, commit `f4eb31d`, 2026-05-23). Es Python puro y no necesita Django.

Si la web cambia una regla:

1. Vuelvan a copiar la carpeta `backend/agente/` encima de `motor/agente/`.
2. Ejecuten `docker compose up -d --build motor`.

`version_motor` es una huella del contenido de `agente/`. Los niveles calculados con reglas nuevas quedan marcados con otra versión.

## Configuración

Variables de entorno, que se pueden poner en un `.env` en la raíz:

| Variable | Por defecto | Uso |
|---|---|---|
| `MOTOR_DB_URL` | `postgresql://motor_servicio_local:motor_local@host.docker.internal:54322/postgres` | Conexión directa a Postgres. Para Supabase en la nube se usa la conexión directa o el pooler en **modo sesión**: en modo transacción no llegan los `NOTIFY`. |
| `MOTOR_BARRIDO_SEG` | `60` | Cada cuánto revisa pendientes aunque no llegue aviso |
| `MOTOR_UNA_VEZ` | — | `1` = procesa lo pendiente y termina |

## Sin Docker

```bash
cd motor
python3 -m venv .venv && . .venv/bin/activate
pip install -r requirements.txt
python servicio.py          # usa 127.0.0.1:54322 por defecto
```

## Pruebas

```bash
cd motor && pip install pytest psycopg[binary]
python -m pytest -q
# contra el Supabase local:
MOTOR_DB_URL_PRUEBAS=postgresql://motor_servicio_local:motor_local@127.0.0.1:54322/postgres python -m pytest -q
```

## Problemas comunes

| Síntoma | Causa | Solución |
|---|---|---|
| El log repite `Sin conexión a Supabase` | Supabase está apagado | `supabase start`; el motor se conecta solo |
| `password authentication failed for user "motor_servicio_local"` | La base se creó antes de que existiera ese usuario en `seed.sql` | `supabase db reset` (borra los datos locales) |
| El resultado sigue en "calculando" | El contenedor no está corriendo | `docker ps`; si no aparece, `docker compose up -d motor` |
