
# CampusBite — despliegue con Docker Compose

Integrantes:

- Mateo Orellana  
- Sebastián Alvarado  
---

CampusBite permite crear pedidos por REST, registrar la venta con TCP, solicitar la preparación por XML-RPC y notificar cambios por WebSocket. PostgreSQL conserva los pedidos y su estado, mientras Nginx actúa como proxy inverso y único punto de entrada al sistema.

> **Nota sobre mecanismos de comunicación:** El despliegue integra los tres mecanismos principales de comunicación entre servicios (**REST**, **TCP** y **XML-RPC**) junto con **WebSocket** (conservado de la práctica anterior) para enviar actualizaciones de estado en tiempo real hacia la interfaz web, todos levantados dentro del mismo entorno de Docker Compose.

## Arranque desde un clon limpio

Requisitos: Docker Desktop iniciado (Windows) o Docker Engine con el plugin Docker Compose (Linux/macOS). No se requiere instalar Python en el host para levantar el sistema.

En PowerShell, desde la raíz del repositorio:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\up.ps1
```

En Linux/macOS:

```sh
sh ./scripts/up.sh
```

El script crea `.env` con una contraseña aleatoria local si todavía no existe (o si `DB_PASSWORD` está vacío) y ejecuta `docker compose up --build --detach --wait`. El archivo `.env` está excluido de Git mediante `.gitignore`. Para cambiar puertos, réplicas o tiempos de espera, edita `.env` antes de volver a levantar Compose.

Cada servicio propio cuenta con su `Dockerfile`:

* Las imágenes Python fijan `python:3.12.16-slim-bookworm` y ejecutan el proceso con usuario sin privilegios (`campusbite`, UID/GID `10001`).
* Los contenedores Nginx (`proxy` y `web`) fijan `nginx:1.30.8-alpine3.24` y corren con usuario sin privilegios (`nginx`).
* `api` y `notificaciones` copian e instalan `requirements-*.txt` antes del código fuente para aprovechar la caché de capas de Docker.
* Todos los servicios incluyen `.dockerignore` específicos para excluir archivos innecesarios del contexto de construcción.

La interfaz web queda disponible en `http://localhost:8080` (o en el puerto configurado en `APP_PORT`). La API REST se consume a través del proxy (`POST /pedidos`, `GET /pedidos/{pedido_id}`, `GET /reportes/ventas`, `/health` y `/openapi.json`).

## Servicios y comunicación

| Servicio | Función | Comunicación interna | Publicado en el host |
| --- | --- | --- | --- |
| `proxy` | Proxy inverso Nginx; enruta interfaz web, REST y WebSocket | HTTP y WebSocket | Único puerto: `APP_PORT` → `PROXY_PORT` (8080) |
| `web` | Interfaz web estática | HTTP desde `proxy` | No |
| `api` (`API_REPLICAS`, 2 por defecto) | Validación, persistencia en PostgreSQL y coordinación de pedidos | REST; cliente TCP, XML-RPC y WebSocket | No |
| `caja` | Valida y registra ventas; emite comprobante simulado | TCP (JSON delimitado por salto de línea) | No |
| `cocina` | Simula preparación y responde estados | XML-RPC | No |
| `notificaciones` | Distribuye cambios de estado a clientes conectados | WebSocket | No |
| `db` | Persistencia de pedidos e idempotencia | PostgreSQL | No |

El diagrama de redes, volúmenes y puertos se encuentra en [docs/diagrama_despliegue.md](docs/diagrama_despliegue.md) y las decisiones de arquitectura en [docs/adr/](docs/adr/).

## Flujo de un pedido

1. `web/app.js` (`realizarPedido()`) construye el JSON del pedido, genera un UUID para la cabecera `Idempotency-Key` y envía `POST /pedidos`.
2. `api/main.py` (`crear_pedido_endpoint()`) valida la cabecera, delega el registro en `almacen.crear_pedido()` (PostgreSQL) y devuelve HTTP `202` si es nuevo o `200` si es un reintento con la misma clave. Las tareas de notificación y procesamiento se programan mediante `BackgroundTasks`.
3. `api/coordinador.py` (`procesar_pedido()`) envía la venta a `caja` mediante `api/servicios.py::enviar_venta_tcp()`. Si caja confirma, actualiza el estado y llama a `cocina` con `preparar_pedido_rpc()`.
4. `caja` responde `VENTA_CONFIRMADA` o un error de negocio; `cocina` responde `LISTO` o `ERROR_COCINA`.
5. La API persiste el estado oficial en PostgreSQL y lo publica mediante `api/notificaciones_cliente.py::publicar_estado_pedido()` hacia `notificaciones/main.py`, que lo retransmite por `/ws/pedidos/{pedido_id}`.
6. Si el cliente pierde la conexión WebSocket, puede reintentar la conexión o consultar el estado oficial por REST (`GET /pedidos/{pedido_id}`).

Estados del pedido: `RECIBIDO` → `PENDIENTE_CAJA` / `VENTA_CONFIRMADA` → `EN_PREPARACION` → `LISTO` (o estados finales de error `ERROR_CAJA` y `ERROR_COCINA`). El detalle técnico está en [docs/flujo_y_codigo.md](docs/flujo_y_codigo.md).

## Variables de entorno

Toda la configuración de puertos, credenciales, direcciones internas, tiempos de espera y réplicas se gestiona desde `.env` (basado en `.env.example`):

* **Entrada, proxy, interfaz y escalado:** `APP_PORT`, `PROXY_PORT`, `WEB_PORT`, `API_REPLICAS`.
* **Direcciones y puertos de servicios internos:** `API_HOST`, `API_PORT`, `WEB_HOST`, `CAJA_HOST`, `CAJA_PORT`, `COCINA_HOST`, `COCINA_PORT`, `NOTIFICACIONES_HOST`, `NOTIFICACIONES_PORT`.
* **Base de datos PostgreSQL:** `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER`, `DB_PASSWORD`, `DB_CONNECT_TIMEOUT_SECONDS`.
* **Timeouts y parámetros operativos:** `TCP_TIMEOUT_SECONDS`, `TCP_MAX_MESSAGE_BYTES`, `RPC_TIMEOUT_SECONDS`, `NOTIFICACIONES_WS_TIMEOUT_SECONDS`, `COCINA_PREPARACION_SEGUNDOS`.

Las variables `*_HOST` deben corresponder a nombres de servicio o alias DNS resolubles dentro de las redes definidas en `docker-compose.yml` (`edge` y `backend`).

## Datos, configuración y límites

* `api/base_datos.py` inicializa la tabla `pedidos` y el índice único sobre `clave_idempotencia`; `api/almacen.py` utiliza PostgreSQL cuando `DB_HOST` tiene valor.
* `postgres_data` es un volumen nombrado de Docker: `docker compose down` conserva los datos y `docker compose down --volumes` los elimina.
* `caja` (`RegistroVentas`), `cocina` (`ServicioCocina`) y `notificaciones` (`main.py`) conservan sus registros auxiliares y conexiones activas en memoria RAM, por lo que se despliegan en una única réplica según lo documentado en [ADR-003](docs/adr/ADR-003-escalabilidad.md).
* `BackgroundTasks` de FastAPI ejecuta el procesamiento en memoria del proceso que atendió la solicitud: si una réplica cae abruptamente mientras procesa un pedido, la fila sobrevive en PostgreSQL pero la tarea interrumpida no se reencola automáticamente al reiniciar el contenedor.

## Pruebas automatizadas y scripts de verificación

Para ejecutar la suite unitaria localmente con Python:

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
Remove-Item Env:DB_HOST -ErrorAction SilentlyContinue
python -m pytest pruebas -q
```

Para verificar los escenarios de calidad sobre los contenedores en ejecución (ver [docs/evidencias/README.md](docs/evidencias/README.md)):

* `.\scripts\evidencia_memoria_replicas.ps1`: demuestra la inconsistencia de idempotencia entre dos réplicas cuando operan en memoria sin PostgreSQL.
* `.\scripts\prueba_aislamiento.ps1`: comprueba desde el host que los puertos internos están cerrados y que únicamente responde el proxy en `APP_PORT`.
* `.\scripts\prueba_caida_replicas.ps1`: provoca una terminación abrupta (`SIGKILL`) en una réplica de `api` durante una carga de pedidos y verifica la continuidad del servicio y la recuperación automática del contenedor.

## Detener el sistema

```powershell
docker compose down
```

## Documentación de entrega

* [Diagrama de despliegue](docs/diagrama_despliegue.md)
* [Escenarios de calidad](docs/escenarios_calidad.md)
* [Flujo y funciones del código](docs/flujo_y_codigo.md)
* [ADR 001 — Estado y PostgreSQL](docs/adr/ADR-001-estado-postgresql.md)
* [ADR 002 — Exposición y redes](docs/adr/ADR-002-redes-y-exposicion.md)
* [ADR 003 — Escalabilidad](docs/adr/ADR-003-escalabilidad.md)
* [Pruebas automatizadas](docs/pruebas.md)
* [Evidencias de ejecución](docs/evidencias/README.md)
* [Bitácora de IA](docs/bitacora_ia.md)
