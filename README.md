<div align="center">
  <img src="docs/img/logo-mindmetrics.png" alt="Logo MindMetrics" width="150">
  <h1>MindMetrics Móvil</h1>
  <p><strong>Tu bienestar emocional, en el bolsillo: registra cómo te sientes, entiende tus patrones y recibe acompañamiento cada día.</strong></p>

  [![Flutter](https://img.shields.io/badge/App-Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev/)
  [![Dart](https://img.shields.io/badge/Lenguaje-Dart-0175C2?style=for-the-badge&logo=dart&logoColor=white)](https://dart.dev/)
  [![Android](https://img.shields.io/badge/Plataforma-Android-3DDC84?style=for-the-badge&logo=android&logoColor=white)](https://www.android.com/)
  <br>
  [![Supabase](https://img.shields.io/badge/Backend-Supabase-3FCF8E?style=for-the-badge&logo=supabase&logoColor=white)](https://supabase.com/)
  [![PostgreSQL](https://img.shields.io/badge/Base%20de%20datos-PostgreSQL-4169E1?style=for-the-badge&logo=postgresql&logoColor=white)](https://www.postgresql.org/)
  [![Deno](https://img.shields.io/badge/Edge%20Functions-Deno-000000?style=for-the-badge&logo=deno&logoColor=white)](https://deno.com/)
  <br>
  [![Python](https://img.shields.io/badge/Motor%20experto-Python%203.12-3776AB?style=for-the-badge&logo=python&logoColor=white)](https://www.python.org/)
  [![Docker](https://img.shields.io/badge/Contenedor-Docker-2496ED?style=for-the-badge&logo=docker&logoColor=white)](https://www.docker.com/)
  [![Brevo](https://img.shields.io/badge/Correo-Brevo-0B996E?style=for-the-badge&logo=brevo&logoColor=white)](https://www.brevo.com/)
</div>

---

## 🚀 Sobre el proyecto

**MindMetrics Móvil** es la app de **MindMetrics**, una plataforma predictiva y preventiva para la gestión de la salud mental, orientada a la población adulta de Santiago de Cali.

La app acompaña a la persona en su día a día. Con un toque registra su ánimo, emociones, hábitos y actividades. Un **motor experto** analiza esa información y calcula su nivel de bienestar emocional, y con ese resultado la app le **recomienda actividades, juegos y ejercicios de respiración** y avisa cuando detecta señales de riesgo.

> ⚠️ MindMetrics es una herramienta de acompañamiento. **No reemplaza la atención de un profesional de salud mental.**

Proyecto de la materia **Computación Móvil**.

### ✨ Características principales

* **🔐 Seguridad desde el inicio:** verificación en dos pasos con un código enviado al correo al entrar desde un celular nuevo, bloqueo tras varios intentos fallidos y consentimiento explícito de datos sensibles según la Ley 1581 de 2012.
* **🧠 Motor experto en tiempo real:** calcula el nivel de riesgo (1 a 5) de la evaluación inicial y de cada encuesta diaria en menos de un segundo.
* **📅 Historia emocional:** calendario en colores con el ánimo de cada día, sus emociones, hábitos, actividades y notas.
* **🎮 Juegos de bienestar:** respiración sostenida, tensión y relajación, memoria de emociones y un jardín emocional que crece con la constancia.
* **🔔 Recordatorios:** recordatorio diario para registrar el ánimo y avisos antes de cada actividad.
* **🛡️ Privacidad por diseño:** cada persona solo puede ver sus propios datos (Row Level Security), y puede eliminar su cuenta cuando quiera.
* **📶 Pensada para el celular:** los registros se sincronizan sin que una edición vieja pise una más nueva.

---

## Funcionalidades

| Área | Requerimientos |
| :--- | :--- |
| **Entrada y cuenta** | Bienvenida (RF-01) · Consentimiento de datos sensibles (RF-02) · Registro (RF-03) · Inicio de sesión con bloqueo por intentos (RF-04) · Verificación en dos pasos por correo (RF-05) · Recuperar contraseña (RF-06) |
| **Inicio** | Saludo personalizado (RF-07) · Navegación principal (RF-10) · Ver y editar perfil (RF-23) |
| **Ánimo** | Registro rápido de ánimo con emociones y factores (RF-08) · Regla de alerta (RF-08 CA-8) · Recomendación del día (RF-09) |
| **Seguimiento** | Calendario emocional (RF-11) · Actividades con recordatorio (RF-12) · Registro diario de hábitos (RF-13) · Recordatorio diario (RF-22) |
| **Juegos** | Catálogo (RF-14) · Ejecución común (RF-15) · Jardín emocional (RF-16) · Memoria de emociones (RF-17) · Respiración sostenida (RF-18) · Tensión y respiración (RF-19) |
| **Evaluación** | Evaluación inicial obligatoria (con la mascota o el formulario) y encuesta diaria (RF-20) |
| **Citas y cuenta** | Agendar cita (RF-21) · Cambiar contraseña (RF-24) · Eliminar cuenta con desactivación inmediata y borrado a los 30 días (RF-25) |

---

## Stack tecnológico

| Componente | Tecnología | Propósito |
| :--- | :--- | :--- |
| **App móvil** | Flutter (Dart 3), Riverpod, go_router | Interfaz, navegación y estado de la app en Android |
| **Autenticación** | Supabase Auth | Registro, sesión, códigos de verificación y recuperación de contraseña |
| **Base de datos** | PostgreSQL (Supabase) + Row Level Security | Datos del usuario, aislados por persona |
| **Lógica de servidor** | Edge Functions (Deno) · pg_cron | Bloqueo de inicio de sesión y 2FA · purga programada de cuentas eliminadas |
| **Motor experto** | Python 3.12 + psycopg | Estimación del nivel de riesgo emocional |
| **Contenedores** | Docker & Docker Compose | Ejecución aislada del motor experto |
| **Correo** | Brevo (SMTP) | Envío de códigos de verificación y de recuperación |
| **Pruebas** | pgTAP · flutter_test · pytest | Pruebas de base de datos, app y motor |

---

## 📦 Arquitectura

```
 ┌──────────────┐   HTTPS    ┌──────────────────────────────────────┐
 │  App Flutter │ ─────────▶ │ Supabase                             │
 │  (Android)   │ ◀───────── │  · Auth (registro, códigos, sesión)  │
 └──────────────┘            │  · PostgreSQL + RLS                  │
                             │  · Edge Function bloqueo-login       │
                             │  · pg_cron (purga de cuentas RF-25)  │
                             └───────────┬───────────────▲──────────┘
                                         │ pg_notify     │ resultado
                                         ▼               │
                             ┌──────────────────────────────────────┐
                             │ Motor experto (Python · Docker)      │
                             │  calcula el nivel de riesgo 1–5      │
                             └──────────────────────────────────────┘
          Correos con los códigos 2FA y de recuperación: SMTP de Brevo
```

* **App:** cada funcionalidad vive en `movil/lib/features/<funcionalidad>/` con sus capas `data`, `domain` y `presentation`.
* **Supabase:** todas las tablas tienen Row Level Security, y las funciones sensibles son `security definer` con `search_path` vacío.
* **Motor experto:** escucha la base de datos con `LISTEN`/`NOTIFY`. Cuando llega una evaluación o encuesta, calcula el nivel y lo guarda. Si estuvo apagado, procesa lo pendiente al volver. Más detalles en [`motor/LEEME.md`](motor/LEEME.md).

### Estructura del repositorio

```
movil/                App Flutter
supabase/
  ├── migrations/     Esquema de la base de datos (una migración por requerimiento)
  ├── tests/          Pruebas pgTAP
  ├── functions/      Edge Function bloqueo-login
  ├── templates/      Plantillas de los correos
  └── seed.sql        Usuario demo (solo local)
motor/                Motor experto (Dockerfile, agente/, servicio.py)
docker-compose.yml    Levanta el motor
```

---

## Configuración y ejecución local

### Requisitos previos

* [Flutter](https://docs.flutter.dev/get-started/install) y un emulador de Android
* [Docker](https://www.docker.com/)
* [Supabase CLI](https://supabase.com/docs/guides/cli)

### Pasos para iniciar el entorno

1. **Clonar el repositorio:**
   ```bash
   git clone https://github.com/Nas-vs/mindMetrics-Movil.git
   cd mindMetrics-Movil
   ```

2. **Levantar Supabase local** (base de datos, Auth, Edge Functions y Mailpit):
   ```bash
   supabase start
   supabase db reset        # aplica las migraciones y crea el usuario demo
   ```

3. **Levantar el motor experto:**
   ```bash
   docker compose up -d --build motor
   docker logs -f mindmetrics-motor    # debe decir "conectado a Supabase"
   ```

4. **Correr la app:**
   ```bash
   cd movil
   flutter pub get
   flutter run              # el emulador usa http://10.0.2.2:54321
   ```

| Servicio local | Dirección |
| :--- | :--- |
| API de Supabase | http://127.0.0.1:54321 |
| Supabase Studio | http://127.0.0.1:54323 |
| Mailpit (aquí llegan los correos con los códigos) | http://127.0.0.1:54324 |

**Usuario demo (solo local):** `demo@mindmetrics.co` / `Prueba123`

### Pruebas

```bash
supabase test db                          # base de datos (pgTAP)
cd movil && flutter analyze && flutter test   # app
cd motor && python -m pytest -q           # motor experto
```

---

## Despliegue en producción

| Pieza | Dónde |
| :--- | :--- |
| Base de datos, Auth y Edge Function | Supabase Cloud |
| Correos (2FA y recuperación) | Brevo, configurado como SMTP en Supabase Auth |
| Motor experto | Servidor en AWS con Docker |
| Descarga del APK | Página web en el mismo servidor, con HTTPS |

**La app** se compila apuntando a Supabase Cloud:

```bash
flutter build apk --release \
  --dart-define=SUPABASE_URL=https://<proyecto>.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=<publishable-key>
```

**El motor** lee su conexión de la variable `MOTOR_DB_URL` en un archivo `.env` junto a `docker-compose.yml` (ver [`.env.example`](.env.example)). En producción usa el *Session pooler* de Supabase, porque el modo *transaction* no entrega los `NOTIFY`.

> 🔒 Nunca se suben al repositorio la `service_role key`, la contraseña de la base de datos, la del usuario del motor ni la clave SMTP.

---

## Equipo

* Juliana Pérez
* Samuel Orozco
* Julián Gómez
* Nasly Valencia

**Flujo de trabajo:** cada integrante trabaja en `dev/<nombre>` → Pull Request a `develop` → `main` en cada entrega.
