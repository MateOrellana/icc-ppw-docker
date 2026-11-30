# CampusBite — despliegue individual con Docker Compose

CampusBite permite crear pedidos por REST, registrar la venta con TCP, solicitar la preparación por XML-RPC y notificar cambios por WebSocket. PostgreSQL conserva los pedidos y su estado. Nginx publica la interfaz y enruta las solicitudes.

> **Alcance:** este repositorio conserva los cuatro mecanismos del proyecto anterior: REST, TCP, XML-RPC y WebSocket. El texto de esta práctica menciona tres mecanismos en total. La entrega debe declarar esta diferencia; no se afirma que el número coincida con ese requisito.

## Arranque desde un clon limpio

Requisitos: Docker Desktop iniciado (Windows) o Docker Engine y el plugin Docker Compose (Linux/macOS). No se necesita instalar Python para levantar los contenedores.

En PowerShell, desde la raíz del repositorio:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\up.ps1
```

En Linux/macOS:

```sh
sh ./scripts/up.sh
```

El script crea `.env` con una contraseña aleatoria si todavía no existe y ejecuta `docker compose up --build --detach --wait`. `.env` está excluido de Git. Para cambiar puertos o tiempos, edita las variables de `.env` antes de volver a levantar Compose.

Cada servicio propio tiene su Dockerfile. Las imágenes Python fijan `python:3.12.16-slim-bookworm`; Nginx fija `1.30.8-alpine3.24`. API, Caja, Cocina y notificaciones usan usuario sin privilegios (`10001`); los contenedores Nginx usan `nginx`. API/notificaciones instalan dependencias antes de copiar el código para aprovechar la caché. El repositorio incluye `.dockerignore` y reglas de exclusión específicas junto a los Dockerfiles.

La interfaz queda en `http://localhost:8080` (o en el puerto `APP_PORT`). La API REST pasa por el proxy: `POST /pedidos`, `GET /pedidos/{pedido_id}` y `GET /reportes/ventas`; la documentación interactiva está en `/docs`.

## Servicios y comunicación

| Contenedor/servicio | Función | Comunicación dentro del sistema | Publicado en el host |
|---|---|---|---|
| `proxy` | Entrada Nginx; enruta UI, REST y WebSocket | HTTP y WebSocket | Único puerto: `APP_PORT` → 8080 |
| `web` | Interfaz estática | HTTP desde `proxy` | No |
| `api` (2 réplicas) | Validación, pedidos, persistencia y orquestación | REST; cliente TCP, XML-RPC y WebSocket | No |
| `caja` | Valida y registra ventas; comprobante simulado | TCP, JSON por línea | No |
| `cocina` | Simula preparación y responde estados | XML-RPC | No |
| `notificaciones` | Distribuye estados a clientes conectados | WebSocket | No |
| `db` | Persistencia de pedidos | PostgreSQL | No |

El diagrama de redes, volumen y puertos está en [docs/diagrama_despliegue.md](docs/diagrama_despliegue.md). Las decisiones están en [docs/adr](docs/adr/).

## Flujo de un pedido

1. `web/app.js`, función `realizarPedido()`, crea el JSON y una cabecera `Idempotency-Key`, y hace `POST /pedidos`.
2. `api/main.py`, función `crear_pedido_endpoint()`, valida la cabecera, llama a `almacen.crear_pedido()` y responde `202` para un pedido nuevo. Las tareas de notificación y procesamiento se programan con `BackgroundTasks`.
3. `api/coordinador.py`, función `procesar_pedido()`, envía la venta a caja con `api/servicios.py::enviar_venta_tcp()`. Si caja confirma, cambia el estado y llama a cocina con `preparar_pedido_rpc()`.
4. Caja responde `VENTA_CONFIRMADA` o un error de negocio. Cocina responde `LISTO` o `ERROR_COCINA`.
5. La API conserva el estado oficial en PostgreSQL y lo publica con `api/notificaciones_cliente.py::publicar_estado_pedido()`. `notificaciones/main.py` lo retransmite a quienes estén conectados a `/ws/pedidos/{pedido_id}`.
6. Si el navegador se desconecta, puede volver a consultar el pedido por REST. Al conectar WebSocket, el servidor intenta recuperar el estado desde la API.

Estados: `RECIBIDO` → `PENDIENTE_CAJA`/`VENTA_CONFIRMADA` → `EN_PREPARACION` → `LISTO`; errores finales: `ERROR_CAJA` y `ERROR_COCINA`. El detalle de código está en [docs/flujo_y_codigo.md](docs/flujo_y_codigo.md).

## Datos, configuración y límites

- `api/base_datos.py` crea la tabla `pedidos`; `api/almacen.py` usa PostgreSQL cuando `DB_HOST` tiene valor. Los pedidos, estado, ítems, total y clave/huella de idempotencia están en la tabla.
- `GET /reportes/ventas` calcula sus cifras a partir de los pedidos y sus estados; no existe una tabla independiente de ventas.
- `postgres_data` es un volumen nombrado. `docker compose down` conserva los datos; `docker compose down --volumes` elimina también el volumen.
- El catálogo/precios siguen definidos en código (`api/almacen.py`, `CATALOGO`). La API calcula el total con esos precios, no confía en un total enviado por el navegador.
- Caja conserva sus ventas/idempotencia en RAM (`caja_facturacion/comprobantes.py::RegistroVentas`); cocina conserva pedidos en RAM (`cocina/servidor_rpc.py::ServicioCocina`); conexiones y último evento WebSocket también son memoria local (`notificaciones/main.py`). Esos datos no son durables ni compartidos entre réplicas.
- `api/coordinador.py::recuperar_pedido()` permite reanudar un pedido si se invoca, pero no hay un proceso de arranque que recorra pedidos pendientes. `BackgroundTasks` tampoco es una cola durable: si el proceso cae en ese intervalo, el pedido puede permanecer pendiente aunque la fila sobreviva en PostgreSQL.
- Caja genera un comprobante simulado y cocina simula el tiempo de preparación. No hay pasarela de pago, impresora fiscal ni preparación física.
- Variables principales: `APP_PORT`, `API_PORT`, `CAJA_PORT`, `COCINA_PORT`, `NOTIFICACIONES_PORT`, `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER`, `DB_PASSWORD`, `TCP_TIMEOUT_SECONDS`, `RPC_TIMEOUT_SECONDS`, `NOTIFICACIONES_WS_TIMEOUT_SECONDS` y `COCINA_PREPARACION_SEGUNDOS`. El máximo de reintentos TCP es una constante `MAX_INTENTOS_TCP = 2` en `api/coordinador.py`, no una variable de entorno.
- Los nombres DNS internos `caja`, `cocina`, `api` y `notificaciones` están asignados en `docker-compose.yml`; sus puertos sí se parametrizan. Cambiar nombres de servicios requiere actualizar también esas direcciones internas.

## Pruebas automatizadas

Los módulos de prueba están en `pruebas/`. Para ejecutarlos localmente con Python:

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
Remove-Item Env:DB_HOST -ErrorAction SilentlyContinue
python -m pytest pruebas -q
```

En la documentación de [pruebas](docs/pruebas.md) se resume qué comprueba cada archivo. Este README no declara resultados de una ejecución no archivada.

## Detener el sistema

```powershell
docker compose down
```

Este comando elimina los contenedores y conserva `postgres_data`. Para borrar intencionalmente los datos persistidos se usa `docker compose down --volumes`.

## Documentación de entrega

- [Diagrama de despliegue](docs/diagrama_despliegue.md)
- [Escenarios de calidad](docs/escenarios_calidad.md)
- [Flujo y funciones del código](docs/flujo_y_codigo.md)
- [ADR 001 — estado y base de datos](docs/adr/ADR-001-estado-postgresql.md)
- [ADR 002 — exposición y redes](docs/adr/ADR-002-redes-y-exposicion.md)
- [ADR 003 — escalabilidad](docs/adr/ADR-003-escalabilidad.md)
- [Pruebas automatizadas](docs/pruebas.md)
- [Evidencias de ejecución](docs/evidencias/README.md)
- [Bitácora de IA](docs/bitacora_ia.md)
