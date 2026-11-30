# Flujo y funciones principales

## 1. Entrada REST y persistencia

- `web/app.js::realizarPedido()` construye `estudiante_id`, `items` y `observaciones`; genera un UUID para `Idempotency-Key`; hace `fetch()` a `POST /pedidos`. Si el POST falla, la interfaz no supone que el pedido no se creó: muestra que no pudo confirmar el registro.
- `api/main.py::crear_pedido_endpoint(solicitud, background_tasks, response, idempotency_key)` exige la cabecera, delega el registro en `almacen.crear_pedido()` y distingue pedido nuevo de repetido. Devuelve `202` para nuevo, `200` para el mismo pedido repetido, `409` si la misma clave trae contenido distinto, `400` si falta la clave y `422` para producto desconocido.
- `api/modelos.py::SolicitudCrearPedido` valida estudiante, lista de ítems y observaciones. `EstadoPedido` enumera los estados admitidos. `PedidoRespuesta` define la respuesta con UUID, ítems, total y fechas.
- `api/almacen.py::_calcular_huella()` calcula SHA-256 del JSON normalizado. `crear_pedido()` guarda pedido y clave en PostgreSQL si hay `DB_HOST`; el índice `UNIQUE` de `clave_idempotencia` resuelve la carrera entre réplicas. Con la misma clave compara huella y devuelve el pedido previo o genera conflicto. Sin `DB_HOST`, usa diccionarios y un `RLock` solo dentro de ese proceso.
- `api/base_datos.py::inicializar_esquema()` crea la tabla e índice; `conectar()` abre PostgreSQL con valores de entorno; `comprobar_conexion()` respalda el healthcheck de API.

## 2. Orquestación TCP → XML-RPC

- `api/coordinador.py::procesar_pedido(pedido_id)` toma un `Lock` de proceso para no procesar simultáneamente el mismo UUID en esa réplica y llama a `_procesar_pedido_interno()`.
- `api/servicios.py::construir_solicitud_venta(pedido)` arma un diccionario con versión, `operacion_id`, `pedido_id`, moneda, productos y total. `operacion_id` se deriva de `pedido_id`, por lo que el reintento usa la misma identidad.
- `api/servicios.py::enviar_venta_tcp(pedido)` serializa JSON UTF-8 terminado en `\n`, abre socket con timeout y valida la respuesta. TCP entrega un flujo de bytes, por eso `api/servicios.py::_recibir_linea_tcp()` acumula bytes hasta el delimitador y aplica un máximo de tamaño.
- `caja_facturacion/servidor_tcp.py::ManejadorCaja.handle()` recibe una conexión por solicitud y envía respuesta delimitada. `caja_facturacion/protocolo.py::codificar_mensaje()` y `decodificar_mensaje()` especifican el encuadre JSON por línea.
- `caja_facturacion/comprobantes.py::validar_solicitud_venta()` vuelve a calcular subtotales y total usando `Decimal`; `RegistroVentas.registrar()` hace idempotente `operacion_id` y crea un comprobante simulado. Su diccionario y consecutivo viven en RAM.
- `api/coordinador.py` permite como máximo dos intentos TCP (`MAX_INTENTOS_TCP`). Si no conoce el resultado final, conserva `PENDIENTE_CAJA` para no afirmar que la venta falló.
- Tras `VENTA_CONFIRMADA`, el coordinador cambia a `EN_PREPARACION` y llama `api/servicios.py::preparar_pedido_rpc(pedido_id, productos)`. Este cliente aplica timeout XML-RPC y transforma errores de transporte en `ErrorServicioExterno`.
- `cocina/servidor_rpc.py::ServicioCocina.preparar_pedido(pedido_id, productos)` valida UUID/lista, registra el resultado en un diccionario protegido por `Lock`, duerme el tiempo configurable y devuelve `LISTO` o `ERROR_COCINA`. La preparación es simulada; el registro idempotente es local al proceso. El servidor usa `ThreadingMixIn`.
- Si RPC falla o vence el timeout, el coordinador deja `EN_PREPARACION`: el trabajo remoto pudo terminar antes de perderse la respuesta. No hay reconciliación automática implementada.

## 3. Estados y notificaciones

- `api/almacen.py::actualizar_estado()` aplica `TRANSICIONES_PERMITIDAS` y actualiza la marca de tiempo. En PostgreSQL bloquea la fila con `SELECT ... FOR UPDATE`; rechaza saltos de estado y trata repetir el mismo estado como operación sin cambio.
- `api/coordinador.py::actualizar_y_notificar()` guarda el estado oficial y luego intenta publicar. Un fallo WebSocket se registra, pero no revierte el pedido.
- `api/notificaciones_cliente.py::construir_evento_estado(pedido)` produce un JSON con `tipo`, `pedido_id`, estado, texto y fecha. `publicar_estado_pedido(pedido)` abre conexión WebSocket, envía un mensaje y la cierra; no espera confirmación durable del servicio.
- `notificaciones/main.py::recibir_notificacion()` valida evento, guarda el último estado en memoria y lo envía a las conexiones del pedido. `conectar_estudiante(websocket, pedido_id)` valida UUID, se conecta al pedido y recupera el estado de REST si no lo tiene en su memoria.
- `web/app.js::conectarWebSocket(id)` se conecta al canal del pedido y reintenta hasta cinco veces, esperando dos segundos entre intentos. Luego pide al usuario consultar el estado otra vez por REST.

## 4. Errores, concurrencia y límites de recuperación

- `api/coordinador.py::_pedidos_en_proceso` y su `Lock` son locales a cada proceso API; no forman un bloqueo distribuido entre las dos réplicas.
- La idempotencia REST sí se comparte mediante la restricción única de PostgreSQL. La idempotencia de Caja y Cocina no se comparte entre réplicas de esos servicios.
- `BackgroundTasks` de FastAPI no es una cola durable. `recuperar_pedido()` y `listar_pedidos_recuperables()` existen en `api/coordinador.py`, pero no se llaman durante el lifespan de `api/main.py`; por eso reiniciar un contenedor no implica que los pendientes se reanuden.
- `restart: unless-stopped` intenta recuperar un proceso que termina, no garantiza que la operación pendiente se vuelva a ejecutar ni que cada solicitud en curso finalice sin error.
- Timeouts principales: TCP 3 s, XML-RPC 15 s, evento WebSocket interno 3 s, conexión PostgreSQL 5 s. Están en `api/configuracion.py` y se alimentan desde `docker-compose.yml`/`.env`; la cantidad de intentos TCP está fijada en el coordinador.
