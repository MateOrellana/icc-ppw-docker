# Evidencias de ejecución

Este registro distingue salidas capturadas de resultados comunicados verbalmente. No se incluyen identificadores, estadísticas ni salidas que no hayan sido proporcionados o capturados.

## Resultado observado durante la preparación

- La primera construcción creó las imágenes `campusbite-api`, `campusbite-caja`, `campusbite-cocina`, `campusbite-notificaciones`, `campusbite-proxy` y `campusbite-web`; Compose creó las redes `campusbite_edge`, `campusbite_backend` y el volumen `campusbite_postgres_data`.
- El primer arranque no quedó listo: `web` falló su healthcheck por una directiva `client_body_temp_path` duplicada en Nginx. Las dependencias API y notificaciones tampoco terminaron de iniciar mientras `web` estaba unhealthy.
- Tras retirar la directiva duplicada, se ejecutó `docker compose exec web nginx -t` y la salida pegada fue: `nginx: the configuration file /etc/nginx/nginx.conf syntax is ok` y `nginx: configuration file /etc/nginx/nginx.conf test is successful`.
- El responsable informó después que realizó las comprobaciones manuales y que resultaron bien. No se adjuntaron en esta sesión las transcripciones completas, UUID de pedido, salidas de `pytest` ni capturas de esas comprobaciones; por eso este documento no los presenta como resultados medidos.

## Capturas que se archivan en `imagenes/`

Guarda cada captura con el nombre exacto de la tabla. Las referencias siguientes ya apuntan desde este informe a `../../imagenes/`; al colocar los PNG en la carpeta raíz `imagenes`, se mostrarán aquí. En cada captura deja visible el comando o la pantalla y el resultado. No muestres `.env`, contraseñas ni tokens. A la fecha de esta revisión, las nueve capturas aún no están en la carpeta y sus referencias aparecen pendientes.

| Archivo PNG | Qué debe verse / a qué requisito aporta |
|---|---|
| `01-arranque-servicios-saludables.png` | Terminal con la ejecución de `scripts/up.ps1` y `docker compose ps`: servicios `healthy`, dos réplicas `api` y el proxy arriba. Evidencia de arranque en un comando y readiness. |
| `02-interfaz-pedido-listo-websocket.png` | Navegador con un pedido creado, UUID, estado final `LISTO` y notificación recibida. Evidencia del recorrido integrado y WebSocket. |
| `03-idempotencia-misma-clave.png` | Terminal con dos POST del mismo JSON y `Idempotency-Key`, ambos códigos HTTP y el mismo `pedido_id`. Evidencia de reintento sin duplicado. |
| `04-pedido-antes-de-recrear.png` | Respuesta de `GET /pedidos/{pedido_id}` antes de bajar Compose; UUID y estado legibles. Evidencia inicial para comparar persistencia. |
| `05-pedido-despues-de-recrear.png` | Después de `docker compose down` (sin `--volumes`) y volver a ejecutar `scripts/up.ps1`, respuesta GET con el mismo UUID y estado. Evidencia de persistencia del volumen. |
| `06-solo-el-proxy-publica-puerto.png` | Salida de `docker compose ps` donde el único mapeo al host es el del proxy; los demás servicios muestran puertos internos, sin publicación. Evidencia de aislamiento de DB/servicios internos. |
| `07-api-en-memoria-entre-replicas.png` | Salida de `scripts/evidencia_memoria_replicas.ps1`: la misma clave produce UUID distintos en las dos API con almacenamiento local en memoria. Evidencia del riesgo que evita PostgreSQL compartido. |
| `08-caida-y-recuperacion-de-replica.png` | Terminal mostrando la detención forzada de una réplica API durante solicitudes, el estado posterior de Compose y una solicitud atendida por la réplica restante/reiniciada. Anota si alguna orden quedó pendiente; no ocultes resultados inesperados. |
| `09-pruebas-automatizadas.png` | Ejecución `python -m pytest pruebas -q` y resumen final real de aprobadas/fallidas. |

### Evidencia 01 — Arranque y salud

![01-arranque-servicios-saludables.png](../../imagenes/01-arranque-servicios-saludables.png)

### Evidencia 02 — Pedido y notificación

![02-interfaz-pedido-listo-websocket.png](../../imagenes/02-interfaz-pedido-listo-websocket.png)

### Evidencia 03 — Idempotencia REST

![03-idempotencia-misma-clave.png](../../imagenes/03-idempotencia-misma-clave.png)

### Evidencias 04 y 05 — Persistencia antes y después

![04-pedido-antes-de-recrear.png](../../imagenes/04-pedido-antes-de-recrear.png)

![05-pedido-despues-de-recrear.png](../../imagenes/05-pedido-despues-de-recrear.png)

### Evidencia 06 — Único puerto publicado

![06-solo-el-proxy-publica-puerto.png](../../imagenes/06-solo-el-proxy-publica-puerto.png)

### Evidencia 07 — Comportamiento con memoria local

![07-api-en-memoria-entre-replicas.png](../../imagenes/07-api-en-memoria-entre-replicas.png)

### Evidencia 08 — Caída de una réplica

![08-caida-y-recuperacion-de-replica.png](../../imagenes/08-caida-y-recuperacion-de-replica.png)

### Evidencia 09 — Pruebas automatizadas

![09-pruebas-automatizadas.png](../../imagenes/09-pruebas-automatizadas.png)

Para registrar además una transcripción legible en texto, inicia PowerShell con `Start-Transcript -Path .\docs\evidencias\ejecucion-local.txt`, ejecuta las verificaciones y termina con `Stop-Transcript`. Revisa el archivo antes de subirlo para quitar secretos, credenciales o datos personales. Las capturas no sustituyen una explicación de lo observado.

## Interpretación de fallos esperables

El healthcheck de `api` depende de PostgreSQL. `restart: unless-stopped` reinicia un proceso que cae. No obstante, una tarea `BackgroundTasks` interrumpida no se reencola automáticamente: `api/coordinador.py::recuperar_pedido()` existe, pero el arranque de `api/main.py` no la invoca. Si un pedido queda en `PENDIENTE_CAJA` o `EN_PREPARACION`, el informe debe mostrar ese resultado como límite observado, no ocultarlo.
