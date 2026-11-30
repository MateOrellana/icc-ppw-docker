FROM python:3.12.16-slim-bookworm

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

WORKDIR /app
RUN groupadd --gid 10001 campusbite \
    && useradd --uid 10001 --gid campusbite --no-create-home \
       --shell /usr/sbin/nologin campusbite

# Se instalan dependencias antes de copiar el código para aprovechar la capa.
COPY requirements-notificaciones.txt ./requirements-notificaciones.txt
RUN pip install --no-cache-dir -r requirements-notificaciones.txt

COPY --chown=10001:10001 notificaciones/ ./notificaciones/

USER 10001:10001
EXPOSE 9003
CMD ["uvicorn", "notificaciones.main:app", "--host", "0.0.0.0", "--port", "9003"]
