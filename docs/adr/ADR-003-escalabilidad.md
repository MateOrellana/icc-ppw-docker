# ADR 003: Escalar la API REST y mantener en una réplica los servicios con estado local

**Estado:** Aceptado con limitaciones conocidas
**Fecha:** 2026-12-03
**Escenarios relacionados:** QA-1 (idempotencia entre réplicas), QA-2 (durabilidad de pedidos), QA-4 (continuidad ante caída de una réplica) y QA-6 (resiliencia del cliente WebSocket). Ver [escenarios de calidad](../escenarios_calidad.md).

## Contexto

El sistema debe ejecutar al menos dos réplicas de la API REST detrás del proxy y permitir ajustar el número de réplicas mediante configuración. Sin embargo, cada servicio de CampusBite utiliza un mecanismo de comunicación y manejo de estado distinto, por lo que no todos pueden replicarse de forma segura sin rediseñar su arquitectura interna.

## Decisión

Escalar horizontalmente el servicio `api` mediante `scale: ${API_REPLICAS:-2}` en `docker-compose.yml` detrás del proxy Nginx (que resuelve el nombre DNS `api` con balanceo entre réplicas y todas comparten PostgreSQL). Mantener una única instancia para `caja`, `cocina`, `notificaciones`, `db`, `web` y `proxy`, todos configurados con `restart: unless-stopped`.

## Análisis de escalabilidad por servicio y mecanismo de comunicación

- **API REST (`api` — HTTP/REST) — Escalable con limitaciones:** Corre con `API_REPLICAS` réplicas (2 por defecto). La creación, consulta e idempotencia (`almacen.crear_pedido()`) se comparten de forma segura mediante PostgreSQL y su restricción `UNIQUE`. No obstante, la orquestación asíncrona usa `BackgroundTasks` de FastAPI y un `Lock` local (`_pedidos_en_proceso`) en memoria de cada proceso; esto no es una cola durable ni un bloqueo distribuido.
- **Interfaz estática (`web` — HTTP) — Escalable:** Sirve únicamente archivos estáticos (`index.html`, `app.js`, `estilos.css`) sin estado propio. Puede replicarse sin cambios en el código, aunque se mantiene en 1 instancia por simplicidad operativa.
- **Caja (`caja` — TCP JSON por línea) — No escalable tal como está:** `RegistroVentas` mantiene el mapa de idempotencia (`operacion_id`) y el consecutivo de comprobantes en memoria RAM. Con dos réplicas, un reintento TCP que cayera en otra instancia generaría una venta y un comprobante duplicados.
- **Cocina (`cocina` — XML-RPC síncrono) — No escalable tal como está:** `ServicioCocina._pedidos` almacena el estado de preparación y control de duplicados en RAM local. Escalar este servicio sin estado compartido rompería la idempotencia por `pedido_id` y las consultas de estado.
- **Notificaciones (`notificaciones` — WebSocket) — No escalable tal como está:** Administra las conexiones WebSocket activas de los clientes y el último estado conocido en memoria del proceso. Con múltiples réplicas sin un pub/sub compartido (como Redis), un evento enviado por la API a una réplica no llegaría a un cliente conectado a otra.
- **PostgreSQL (`db`) y Proxy (`proxy`) — Instancia única:** La base de datos usa un volumen local único sin replicación maestro-réplica, y el proxy publica un único puerto en el host.

## Consecuencias

- **Ventajas:** Se cumple la redundancia de la API REST detrás del proxy y se puede cambiar el número de réplicas en vivo ajustando `API_REPLICAS` en `.env`. Si cae una réplica de `api`, la otra continúa aceptando solicitudes y Docker reinicia automáticamente el contenedor caído.
- **Limitación documentada ante caídas:** Si una réplica de la API termina abruptamente (`SIGKILL`) mientras ejecuta una tarea en segundo plano (`BackgroundTasks`), el pedido queda guardado en PostgreSQL, pero la tarea interrumpida no se reencola automáticamente (aunque `api/coordinador.py` define `listar_pedidos_recuperables()` y `recuperar_pedido()`, el arranque de `api/main.py` no las invoca). Por ello, algún pedido en vuelo puede quedar en estado `RECIBIDO`, `PENDIENTE_CAJA` o `EN_PREPARACION`.
- **Decisión de no introducir un broker adicional:** Se optó por no agregar Redis ni RabbitMQ para no introducir infraestructura extra fuera de lo necesario y mantener el diseño transparente, documentando y demostrando exactamente hasta dónde llega la tolerancia a fallos actual.

## Atributos de calidad

Mejora **QA-4** (disponibilidad de la API para nuevas solicitudes y consultas ante caída de una réplica) y mantiene **QA-1** y **QA-2** gracias a PostgreSQL. Respecto a **QA-6**, si el canal WebSocket se interrumpe, el navegador reintenta reconectar y puede consultar siempre el estado oficial en REST.

## Verificación

1. Ejecutar `scripts/evidencia_memoria_replicas.ps1` para demostrar que sin PostgreSQL las dos réplicas devuelven UUID distintos para una misma `Idempotency-Key`.
2. Ejecutar `scripts/prueba_caida_replicas.ps1`, que envía pedidos continuos al proxy mientras termina abruptamente una réplica de `api` con `SIGKILL`, comprobando: continuidad del servicio por la otra réplica, reinicio automático por `restart: unless-stopped` y estado final real de todos los pedidos en PostgreSQL.
3. Validar el escalado dinámico cambiando `API_REPLICAS=3` en `.env`, levantando con `scripts/up.ps1` y verificando tres contenedores `api` en `docker compose ps`.
