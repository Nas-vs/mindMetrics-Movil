# Motor experto de MindMetrics para el Supabase de la app móvil.
FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY agente/ agente/
COPY servicio.py .

# Sin privilegios de root dentro del contenedor.
RUN useradd --system --uid 10001 motor
USER motor

CMD ["python", "servicio.py"]
