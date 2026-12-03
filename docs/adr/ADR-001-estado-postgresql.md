# ADR 001: Persistir pedidos e idempotencia en PostgreSQL

**Estado:** Aceptado
**Fecha:** 2026-12-03
**Escenarios relacionados:** QA-1 (idempotencia compartida), QA-2 (persistencia tras recrear contenedores) y QA-4 (consulta consistente entre réplicas). Ver [escenarios de calidad](../escenarios_calidad.md).

## Contexto

En la versión inicial de CampusBite, la API REST guardaba los pedidos y el registro de claves de idempotencia en diccionarios en memoria RAM. Ese enfoque sirve para desarrollo local con un único proceso, pero falla al pasar a un despliegue contenedorizado con múltiples réplicas: cada instancia de la API mantiene su propia memoria aislada (rompiendo la idempotencia ante reintentos) y cualquier reinicio o recreación de contenedores borra por completo los pedidos registrados.

## Decisión

Incorporar PostgreSQL (`postgres:17.12-alpine3.24`) como servicio dedicado en `docker-compose.yml`, respaldado por el volumen nombrado `postgres_data` montado en `/var/lib/postgresql/data`.

- `api/base_datos.py` crea la tabla `pedidos` y un índice único sobre `clave_idempotencia` al iniciar la aplicación (`lifespan` en `api/main.py`).
- `api/almacen.py` persiste cada pedido (UUID, huella SHA-256 de la solicitud, estado, ítems en `JSONB`, total, moneda y marcas de tiempo) usando PostgreSQL cuando `DB_HOST` está configurado, y mantiene el almacén en memoria solo para la suite de pruebas unitarias locales.
- Los parámetros de conexión (`DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER`, `DB_PASSWORD`, `DB_CONNECT_TIMEOUT_SECONDS`) se inyectan mediante variables de entorno desde `.env`.
- Los scripts `scripts/up.ps1` y `scripts/up.sh` generan `.env` automáticamente a partir de `.env.example` y asignan una contraseña aleatoria si `DB_PASSWORD` está vacío, evitando subir credenciales al repositorio.

## Consecuencias

- **Persistencia ante recreación:** `docker compose down` conserva el volumen `postgres_data`, por lo que los pedidos siguen disponibles al volver a levantar el sistema. Solo `docker compose down --volumes` elimina los datos.
- **Idempotencia entre réplicas:** La restricción `UNIQUE` sobre `clave_idempotencia` y el bloqueo de fila `SELECT ... FOR UPDATE` en las transiciones de estado garantizan consistencia entre todas las réplicas de la API.
- **Alcance del estado:** La durabilidad aplica a los pedidos y su idempotencia en PostgreSQL. El registro de ventas de Caja, el caché de preparación de Cocina y las conexiones/último estado de Notificaciones continúan en memoria RAM, ya que la práctica delimita el cambio de código a la persistencia de pedidos.
- **Límite operativo:** El volumen local protege frente a reinicios y recreación de contenedores, pero no reemplaza una estrategia de respaldos ni replicación de base de datos en producción.

## Alternativas consideradas

- **Mantener los pedidos en memoria:** Descartado porque impide sobrevivir a reinicios y provoca duplicación de pedidos cuando hay dos o más réplicas de la API.
- **SQLite montado en un volumen compartido:** Descartado por limitaciones de concurrencia en escritura simultánea desde múltiples contenedores de la API.
- **Persistir también el estado de Caja, Cocina y Notificaciones:** Descartado para esta entrega para no reescribir la lógica de negocio de los servicios internos fuera del alcance solicitado.

## Atributos de calidad

Esta decisión atiende directamente **QA-1** (fiabilidad e idempotencia compartida entre réplicas) y **QA-2** (persistencia de pedidos tras detener, eliminar y recrear contenedores), además de permitir que en **QA-4** la réplica disponible continúe leyendo el estado oficial de todos los pedidos.

## Verificación

1. Crear un pedido con `POST /pedidos` enviando una clave `Idempotency-Key` y guardar el UUID devuelto.
2. Reintentar la misma solicitud y comprobar que devuelve HTTP `200` con el mismo UUID.
3. Ejecutar `docker compose down` (sin `-v`) y levantar de nuevo el sistema con `scripts/up.ps1` o `scripts/up.sh`.
4. Consultar `GET /pedidos/{pedido_id}` y verificar que el pedido conserva el mismo UUID, estado y total.
5. Contrastar con `scripts/evidencia_memoria_replicas.ps1` el fallo que ocurre cuando las réplicas operan sin PostgreSQL.
