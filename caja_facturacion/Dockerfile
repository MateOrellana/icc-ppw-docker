FROM python:3.12.16-slim-bookworm

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /app
RUN groupadd --gid 10001 campusbite \
    && useradd --uid 10001 --gid campusbite --no-create-home \
       --shell /usr/sbin/nologin campusbite

COPY --chown=10001:10001 caja_facturacion/ ./caja_facturacion/

USER 10001:10001
EXPOSE 9001
CMD ["python", "-m", "caja_facturacion.servidor_tcp", "--host", "0.0.0.0", "--puerto", "9001"]
