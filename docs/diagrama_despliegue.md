# Diagrama de despliegue

```mermaid
flowchart LR
  estudiante[Estudiante / navegador]
  host[Host Docker: APP_PORT 8080]
  proxy[proxy<br/>Nginx :8080]
  web[web<br/>Nginx estático :8080]
  api1[api réplica 1<br/>FastAPI :8000]
  api2[api réplica 2<br/>FastAPI :8000]
  notif[notificaciones<br/>FastAPI + WebSocket :9003]
  caja[caja<br/>TCP :9001]
  cocina[cocina<br/>XML-RPC :9002]
  db[(db<br/>PostgreSQL :5432)]
  vol[(volumen postgres_data)]

  estudiante -->|HTTP / HTTPS local| host
  host --> proxy
  proxy -->|/ y recursos| web
  proxy -->|/pedidos, /reportes, /docs| api1
  proxy -->|/pedidos, /reportes, /docs| api2
  proxy -->|/ws/pedidos/{id}| notif
  api1 -->|TCP JSON-LF| caja
  api2 -->|TCP JSON-LF| caja
  api1 -->|XML-RPC síncrono| cocina
  api2 -->|XML-RPC síncrono| cocina
  api1 -->|SQL| db
  api2 -->|SQL| db
  api1 -->|WebSocket evento| notif
  api2 -->|WebSocket evento| notif
  notif -.->|GET de estado al reconectar| api1
  notif -.->|GET de estado al reconectar| api2
  db --- vol

  edge((Red edge<br/>bridge))
  backend((Red backend<br/>internal: true))
  proxy ---|miembro| edge
  web ---|miembro| edge
  api1 ---|miembro| edge
  api2 ---|miembro| edge
  notif ---|miembro| edge
  api1 ---|miembro| backend
  api2 ---|miembro| backend
  notif ---|miembro| backend
  caja ---|miembro| backend
  cocina ---|miembro| backend
  db ---|miembro| backend
```

## Redes, almacenamiento y puertos

- `edge`: conecta el proxy con `web`, las réplicas `api` y `notificaciones`.
- `backend`: red interna de Compose (`internal: true`). Conecta API, notificaciones, caja, cocina y PostgreSQL. La base y los servidores TCP/XML-RPC no tienen `ports` publicados.
- `proxy`: única publicación al host, `${APP_PORT:-8080}:8080`. Las rutas REST y WebSocket atraviesan este punto de entrada.
- `postgres_data`: volumen nombrado montado en `/var/lib/postgresql/data` del contenedor `db`.
- Los puertos 8000, 9001, 9002, 9003 y 5432 son puertos internos; cambiar el puerto público requiere cambiar `APP_PORT`.

Las redes y el volumen están definidos en `docker-compose.yml`; los upstreams y rutas del proxy están en `proxy/nginx.conf.template`.

Los escenarios de calidad QA-1 a QA-6 relacionados con el despliegue están en [escenarios_calidad.md](escenarios_calidad.md).
