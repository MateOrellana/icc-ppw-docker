# ADR 002: publicar solo el proxy y separar redes

- **Estado:** Aceptado
- **Fecha:** 2026-11-30
- **Escenarios relacionados:** QA-3 (solo proxy publicado), QA-5 (dependencias listas antes del consumidor) y QA-6 (canal WS por el proxy). Ver [escenarios de calidad](../escenarios_calidad.md).

## Contexto

La interfaz necesita ser accesible desde el navegador. PostgreSQL, Caja y Cocina solo necesitan comunicación este-oeste entre contenedores; exponer sus puertos al host aumenta la superficie accesible y obliga al usuario a recordar varias direcciones.

## Decisión

Publicar solo `proxy` con `${APP_PORT:-8080}:8080`. El proxy enruta `/` al contenedor `web`, rutas REST al upstream `api` y `/ws/` a `notificaciones`. Compose crea `edge` para proxy, web, API y notificaciones y `backend` con `internal: true` para API, notificaciones, Caja, Cocina y DB. Los servicios internos no declaran `ports`.

## Consecuencias

- Un único punto de entrada local simplifica el acceso y permite que REST y WebSocket usen el mismo origen.
- Los nombres de servicio Compose (`api`, `caja`, `cocina`, `db`, `notificaciones`) funcionan como DNS interno; los puertos se parametrizan con entorno.
- La API y notificaciones se conectan a ambas redes porque deben recibir tráfico del proxy y hablar con servicios internos.
- El proxy no se comunica directamente con Caja, Cocina ni DB. La red `backend` no publica esos servicios al host.
- `edge` es una red bridge normal; la restricción de publicación al exterior se implementa al no declarar `ports` para los servicios internos. No se afirma que un firewall de host o reglas de producción estén configurados.

## Alternativas consideradas

- Publicar cada servicio: descartado porque multiplicaría los puntos de entrada y expondría protocolos internos.
- Una sola red: descartada para mantener una separación explícita entre entrada web y backend.

## Atributos de calidad

El diseño reduce exposición de protocolos internos y simplifica la entrada. QA-3 observa el mapeo de puertos; QA-5 comprueba readiness en el arranque; QA-6 conserva un canal público único para la interfaz y WebSocket.

## Verificación

`docker compose ps` debe mostrar un mapeo de host únicamente para `proxy` (`APP_PORT:8080`); `api`, `db`, `caja`, `cocina` y `notificaciones` solo deben mostrar puertos internos o ninguno. Guardar la salida de Compose en `docs/evidencias/`.
