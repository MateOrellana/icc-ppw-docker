# ADR 003: escalar API, mantener servicios con estado en una réplica

- **Estado:** Aceptado con limitaciones
- **Fecha:** 2026-11-30
- **Escenarios relacionados:** QA-1 (idempotencia entre API), QA-2 (pedidos durables), QA-4 (una réplica continúa atendiendo) y QA-6 (reconexión del cliente). Ver [escenarios de calidad](../escenarios_calidad.md).

## Contexto

El servicio REST debe tener al menos dos réplicas detrás del proxy. Escalar los servicios internos también requiere compartir o replicar el estado que hoy guardan localmente.

## Decisión

Configurar `api` con dos réplicas en `docker-compose.yml`. Ambas usan la base PostgreSQL común, y Nginx resuelve el nombre `api` para enrutar las peticiones. Mantener una instancia de `caja`, `cocina` y `notificaciones`; mantener una instancia de PostgreSQL y un proxy.

## Qué puede escalar y qué no, tal como está

- **API REST:** se ejecuta con dos réplicas para endpoints y persistencia compartida. `almacen.crear_pedido()` usa el índice único de PostgreSQL para idempotencia entre réplicas. Sin embargo, `BackgroundTasks`, `_pedidos_en_proceso` y su `Lock` son locales a cada proceso; no constituyen una cola ni un bloqueo distribuido. Escalar la API no garantiza procesamiento exactamente una vez ante carreras o reinicios.
- **Interfaz `web`:** puede tener réplicas porque sirve archivos estáticos sin estado propio, aunque Compose la deja en una.
- **Caja:** no se escala de forma segura con la implementación actual; `RegistroVentas` mantiene idempotencia y consecutivo en RAM. Dos instancias podrían registrar dos veces una misma operación.
- **Cocina:** no se escala de forma segura; `ServicioCocina._pedidos` guarda preparación/resultados en RAM, por instancia.
- **Notificaciones:** no se escala de forma segura; conexiones de estudiantes y último estado están en memoria de un proceso. Dos instancias no comparten los sockets ni los eventos.
- **PostgreSQL:** una instancia con volumen local. Réplicas de base de datos/alta disponibilidad no están configuradas.
- **Proxy:** una instancia en Compose. Escalarla con un único puerto de host requiere otra capa de balanceo o una estrategia adicional que no está incluida.

## Consecuencias

La API cumple el número inicial de dos réplicas con un almacén compartido. Los servicios internos se mantienen en una réplica para evitar inconsistencias de sus mapas de memoria. La política `restart: unless-stopped` reinicia contenedores que terminan, pero no reencola las tareas en vuelo ni restaura el estado RAM de Caja, Cocina o WebSocket.

## Atributos de calidad

La configuración mejora la capacidad de atender REST y la tolerancia a la caída de una instancia para solicitudes nuevas. No garantiza procesamiento exactamente una vez ni reanudación automática de una tarea interrumpida; el alcance de QA-4 debe evaluarse separando disponibilidad de la API y finalización del flujo de negocio.

## Verificación

`scripts/evidencia_memoria_replicas.ps1` fuerza temporalmente el modo memoria de la API y envía la misma clave a cada réplica; IDs distintos muestran que un almacén de RAM no comparte idempotencia. La salida del script y `docker compose ps` se archivan en `docs/evidencias/`. Para validar escalado con PostgreSQL, crear/reintentar una misma clave a través del proxy y comparar el UUID devuelto.
