# ADR 002: Publicar únicamente el proxy y segmentar redes

**Estado:** Aceptado
**Fecha:** 2026-12-03
**Escenarios relacionados:** QA-3 (aislamiento de servicios internos), QA-5 (arranque ordenado por readiness) y QA-6 (punto único de entrada para REST y WebSocket). Ver [escenarios de calidad](../escenarios_calidad.md).

## Contexto

El estudiante solo necesita acceder a la interfaz web, a la API REST y al canal de notificaciones WebSocket desde el navegador. En cambio, PostgreSQL, Caja (TCP) y Cocina (XML-RPC) operan exclusivamente como comunicación interna entre servicios. Exponer cada contenedor al host obligaría a recordar múltiples puertos, complicaría el despliegue y abriría acceso directo a la base de datos y a protocolos internos sin control.

*(Nota sobre mecanismos de comunicación: CampusBite integra los tres mecanismos de comunicación principales —REST, TCP y XML-RPC— junto con WebSocket como canal de notificaciones en tiempo real hacia la interfaz web, todos orquestados dentro del mismo despliegue Compose).*

## Decisión

Publicar únicamente el contenedor `proxy` (Nginx) hacia el host mediante `${APP_PORT:-8080}:${PROXY_PORT:-8080}`, funcionando como único punto de entrada al sistema:

- El proxy enruta `/` hacia `web`, las rutas REST (`/pedidos`, `/reportes`, `/openapi.json`, `/health`) hacia el upstream `api`, y `/ws/` hacia `notificaciones`.
- Tanto `proxy/` como `web/` utilizan plantillas (`nginx.conf.template` + `entrypoint.sh`) para resolver dinámicamente hosts y puertos desde variables de entorno (`PROXY_PORT`, `WEB_PORT`, `API_HOST`, `API_PORT`, `WEB_HOST`, `NOTIFICACIONES_HOST`, `NOTIFICACIONES_PORT`).
- Las direcciones de los servicios internos (`CAJA_HOST`, `COCINA_HOST`, `DB_HOST`, etc.) se configuran por variables de entorno en `.env` y se resuelven mediante el DNS interno de Docker Compose.
- Se definen dos redes en `docker-compose.yml`:
  - `edge` (bridge): conecta `proxy`, `web`, las réplicas de `api` y `notificaciones`.
  - `backend` (`internal: true`): conecta `api`, `notificaciones`, `caja`, `cocina` y `db`.
- Ningún servicio interno declara la directiva `ports`.
- Todos los servicios dependientes usan `depends_on` con `condition: service_healthy` y healthchecks propios para evitar que un consumidor atienda tráfico antes de que sus dependencias estén listas.

## Consecuencias

- **Superficie de exposición reducida:** Desde el host solo es accesible `APP_PORT`. PostgreSQL, Caja, Cocina, la API directa, Web y Notificaciones no responden a conexiones directas desde fuera.
- **Mismo origen para el navegador:** Al pasar la web, REST y WebSocket por el proxy, el cliente opera contra una sola dirección y se simplifica el cambio de puerto público modificando únicamente `APP_PORT` en `.env`.
- **Servicios puente:** `api` y `notificaciones` pertenecen tanto a `edge` como a `backend` porque reciben tráfico del proxy y a la vez se comunican con servicios internos (`db`, `caja`, `cocina` y consulta de estado REST).
- **Aislamiento de `backend`:** Al marcar `backend` con `internal: true`, los contenedores exclusivos de esa red (`db`, `caja`, `cocina`) no tienen salida directa a redes externas ni contacto directo con el proxy.

## Alternativas consideradas

- **Publicar un puerto por cada servicio:** Descartado porque expone la base de datos y protocolos internos (TCP/XML-RPC) al host y contradice el requisito de punto único de entrada.
- **Usar una única red bridge para todos los contenedores:** Descartado porque permite que el proxy tenga visibilidad directa sobre `db`, `caja` y `cocina` sin necesidad operativa.

## Atributos de calidad

La segmentación de redes y el proxy único respaldan **QA-3** (aislamiento de servicios internos), **QA-5** (disponibilidad y arranque ordenado mediante healthchecks) y **QA-6** (acceso unificado para la interfaz y reconexión del cliente).

## Verificación

1. Ejecutar `docker compose ps` y comprobar que solo `proxy` muestra un mapeo de puerto hacia el host (`0.0.0.0:${APP_PORT}->${PROXY_PORT}/tcp`).
2. Ejecutar `scripts/prueba_aislamiento.ps1` desde el host para comprobar mediante pruebas TCP reales (`Test-NetConnection`) que los puertos internos (`8000`, `5432`, `9001`, `9002`, `9003`) rechazan la conexión mientras `APP_PORT` responde correctamente.
