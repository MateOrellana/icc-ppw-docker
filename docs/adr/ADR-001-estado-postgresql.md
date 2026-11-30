# ADR 001: persistir pedidos en PostgreSQL

- **Estado:** Aceptado
- **Fecha:** 2026-11-30
- **Escenarios relacionados:** QA-1 (idempotencia compartida), QA-2 (pedido consultable tras recrear contenedores) y QA-4 (lectura desde la réplica disponible). Ver [escenarios de calidad](../escenarios_calidad.md).

## Contexto

La versión previa guardaba pedidos e idempotencia en memoria de cada API. Con dos réplicas, cada proceso podría ver datos distintos, y al reiniciar se perdería el contenido. La práctica pide que los pedidos sobrevivan a bajar y volver a levantar el sistema.

## Decisión

Usar PostgreSQL `17.12-alpine3.24` como un servicio Compose y montar el volumen nombrado `postgres_data` en `/var/lib/postgresql/data`. `api/base_datos.py` crea `pedidos` e índice único sobre `clave_idempotencia`; `api/almacen.py` persiste pedido, huella, estado, productos, total y fechas. Credenciales llegan por variables de entorno. `scripts/up.ps1` y `scripts/up.sh` generan `.env` con una contraseña local aleatoria si falta.

## Consecuencias

- `docker compose down` conserva el volumen; `docker compose down --volumes` lo elimina.
- Dos API consultan y actualizan el mismo estado y la clave idempotente. El `UNIQUE` de PostgreSQL arbitra claves repetidas entre réplicas.
- El esquema se inicializa al arrancar cada API mediante `lifespan`; no hay servicio separado de migraciones.
- La durabilidad cubre los pedidos en PostgreSQL. No cubre el registro idempotente de ventas en Caja, el caché de cocina ni el historial/conexiones WebSocket, que permanecen en RAM.
- El volumen local protege frente al reemplazo de contenedores, no frente a pérdida del host ni a eliminación explícita del volumen; no hay backup configurado.

## Alternativas consideradas

- Mantener pedidos en memoria: descartado porque no sobrevive reinicios ni sincroniza las dos réplicas.
- Persistir todo el estado de todos los servicios en una base compartida: no implementado en esta práctica; implicaría cambiar Caja, Cocina y notificaciones.

## Atributos de calidad

La decisión mejora durabilidad y consistencia de pedidos/idempotencia entre réplicas. QA-2 se verifica recreando contenedores sin borrar el volumen; QA-1 comparando las respuestas de dos solicitudes con la misma clave.

## Verificación

La comprobación de persistencia requiere crear un pedido, guardar su UUID, ejecutar `docker compose down` sin `--volumes`, arrancar con `scripts/up.ps1` o `scripts/up.sh` y volver a consultar `GET /pedidos/{pedido_id}`. El resultado y su salida de terminal se archivan en `docs/evidencias/`.
