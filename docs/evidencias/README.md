# Evidencias de ejecución

Este documento reúne las evidencias del comportamiento real de CampusBite en Docker Compose: arranque en un solo comando, flujo completo, idempotencia, persistencia, aislamiento de red, inconsistencia con almacenamiento en memoria entre réplicas, caída/recuperación de una réplica y ejecución de pruebas automatizadas.

## Observaciones durante la puesta en marcha y pruebas

- Al construir el despliegue se generaron las seis imágenes propias (`campusbite-api`, `campusbite-caja`, `campusbite-cocina`, `campusbite-notificaciones`, `campusbite-proxy`, `campusbite-web`) junto con la imagen oficial `postgres:17.12-alpine3.24`, las redes `campusbite_edge` y `campusbite_backend`, y el volumen `campusbite_postgres_data`.
- Durante las primeras pruebas el contenedor `web` falló su healthcheck por una directiva `client_body_temp_path` duplicada en la configuración de Nginx, lo cual impidió que `proxy` arrancara gracias a `condition: service_healthy`. Al corregir el archivo y migrar `web/` y `proxy/` a plantillas parametrizadas (`nginx.conf.template` + `entrypoint.sh`), `nginx -t` validó correctamente y todos los contenedores pasaron a `healthy`.
- Se parametrizaron todas las direcciones internas, puertos y número de réplicas (`API_REPLICAS`) desde `.env`, comprobando cambios en vivo de `APP_PORT` y `API_REPLICAS` sin editar código.

## Capturas y registros de verificación

Las nueve capturas de evidencia se encuentran almacenadas en la carpeta `imagenes/` del repositorio y se complementan con los scripts de verificación en `scripts/` (`evidencia_memoria_replicas.ps1`, `prueba_aislamiento.ps1` y `prueba_caida_replicas.ps1`). Ninguna captura ni transcripción expone `.env` ni contraseñas.

| Archivo PNG | Qué demuestra / requisito cubierto |
|---|---|
| `01-arranque-servicios-saludables.png` | Ejecución de `scripts/up.ps1` y salida de `docker compose ps` con todos los servicios en `healthy`, dos réplicas de `api` y el proxy activo (QA-5). |
| `02-interfaz-pedido-listo-websocket.png` | Pedido creado desde la interfaz web pasando por REST, TCP (Caja), XML-RPC (Cocina) y WebSocket hasta estado `LISTO` (QA-6). |
| `03-idempotencia-misma-clave.png` | Dos solicitudes `POST /pedidos` con la misma `Idempotency-Key` y el mismo cuerpo devolviendo HTTP `202` y `200` con idéntico `pedido_id` (QA-1). |
| `04-pedido-antes-de-recrear.png` | Consulta `GET /pedidos/{pedido_id}` antes de ejecutar `docker compose down`, mostrando UUID y estado registrado (QA-2). |
| `05-pedido-despues-de-recrear.png` | Consulta `GET /pedidos/{pedido_id}` tras bajar y volver a levantar Compose (sin `-v`), verificando persistencia del mismo UUID y estado en `postgres_data` (QA-2). |
| `06-solo-el-proxy-publica-puerto.png` | Mapeo de puertos en `docker compose ps` mostrando publicación exclusiva del proxy, complementado con `scripts/prueba_aislamiento.ps1` para verificar conexiones rechazadas a puertos internos desde el host (QA-3). |
| `07-api-en-memoria-entre-replicas.png` | Ejecución de `scripts/evidencia_memoria_replicas.ps1`: sin PostgreSQL compartido, las dos réplicas generan UUID diferentes para la misma `Idempotency-Key`, demostrando la necesidad de ADR-001 (QA-1). |
| `08-caida-y-recuperacion-de-replica.png` | Ejecución de `scripts/prueba_caida_replicas.ps1`: terminación abrupta (`SIGKILL`) de una réplica API mientras se envían pedidos, continuidad de atención por la otra réplica y reinicio automático por `restart: unless-stopped` (QA-4). |
| `09-pruebas-automatizadas.png` | Ejecución de `python -m pytest pruebas -q` con 55 pruebas aprobadas verificando REST, TCP, XML-RPC, WebSocket y coordinador. |

### Evidencia 01 — Arranque y salud de servicios
![01-arranque-servicios-saludables.png](../../imagenes/01-arranque-servicios-saludables.png)

### Evidencia 02 — Flujo integrado y notificaciones WebSocket
![02-interfaz-pedido-listo-websocket.png](../../imagenes/02-interfaz-pedido-listo-websocket.png)

### Evidencia 03 — Idempotencia REST compartida
![03-idempotencia-misma-clave.png](../../imagenes/03-idempotencia-misma-clave.png)

### Evidencias 04 y 05 — Persistencia antes y después de recrear contenedores
![04-pedido-antes-de-recrear.png](../../imagenes/04-pedido-antes-de-recrear.png)
![05-pedido-despues-de-recrear.png](../../imagenes/05-pedido-despues-de-recrear.png)

### Evidencia 06 — Aislamiento y puerto único en el proxy
![06-solo-el-proxy-publica-puerto.png](../../imagenes/06-solo-el-proxy-publica-puerto.png)

### Evidencia 07 — Inconsistencia con almacenamiento en memoria entre réplicas
![07-api-en-memoria-entre-replicas.png](../../imagenes/07-api-en-memoria-entre-replicas.png)

### Evidencia 08 — Caída y recuperación de una réplica API
![08-caida-y-recuperacion-de-replica.png](../../imagenes/08-caida-y-recuperacion-de-replica.png)

### Evidencia 09 — Suite de pruebas automatizadas
![09-pruebas-automatizadas.png](../../imagenes/09-pruebas-automatizadas.png)

## Interpretación de resultados ante caídas

El healthcheck de `api` verifica conectividad real con PostgreSQL, y `restart: unless-stopped` reinicia automáticamente un contenedor cuando su proceso termina de forma inesperada (`SIGKILL`). Se utiliza `SIGKILL` en lugar de `docker stop` porque una detención manual deliberada desactiva el reinicio automático de `unless-stopped`.

Durante la prueba de caída mientras se crean pedidos, el proxy sigue enrutando peticiones a la réplica sana y PostgreSQL conserva todos los pedidos aceptados. Sin embargo, si una réplica cae justo mientras procesa una tarea en segundo plano (`BackgroundTasks`), ese pedido puede quedar en estado intermedio (`RECIBIDO`, `PENDIENTE_CAJA` o `EN_PREPARACION`) porque `BackgroundTasks` vive en la memoria del proceso y `api/main.py` no invoca `recuperar_pedido()` al reiniciar. Este comportamiento es consistente con la arquitectura actual documentada en [ADR-003](../adr/ADR-003-escalabilidad.md).