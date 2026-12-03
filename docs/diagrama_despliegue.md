# Diagrama de despliegue

```mermaid
flowchart LR
    estudiante["Estudiante / Navegador"]
    host["Host Docker<br/>Puerto publicado: APP_PORT (8080)"]

    subgraph edge_net["Red edge (bridge)"]
        proxy["proxy<br/>Nginx :PROXY_PORT (8080)"]
        web["web<br/>Nginx estático :WEB_PORT (8080)"]
        api1["api (réplica 1..N)<br/>FastAPI :API_PORT (8000)<br/>scale: API_REPLICAS (2)"]
        api2["api (réplica 2)<br/>FastAPI :API_PORT (8000)"]
        notif["notificaciones<br/>FastAPI + WebSocket :NOTIFICACIONES_PORT (9003)"]
    end

    subgraph backend_net["Red backend (internal: true)"]
        caja["caja<br/>TCP JSON-LF :CAJA_PORT (9001)"]
        cocina["cocina<br/>XML-RPC :COCINA_PORT (9002)"]
        db[("db<br/>PostgreSQL 17 :DB_PORT (5432)")]
    end

    vol[("Volumen nombrado<br/>postgres_data<br/>/var/lib/postgresql/data")]

    estudiante -->|"HTTP / WS"| host
    host -->|"APP_PORT -> PROXY_PORT"| proxy

    proxy -->|"/"| web
    proxy -->|"/pedidos, /reportes, /openapi.json, /health"| api1
    proxy -->|"/pedidos, /reportes, /openapi.json, /health"| api2
    proxy -->|"/ws/pedidos/{id}"| notif

    api1 -->|"TCP JSON-LF"| caja
    api2 -->|"TCP JSON-LF"| caja
    api1 -->|"XML-RPC síncrono"| cocina
    api2 -->|"XML-RPC síncrono"| cocina
    api1 -->|"SQL (psycopg)"| db
    api2 -->|"SQL (psycopg)"| db
    api1 -->|"WS evento interno"| notif
    api2 -->|"WS evento interno"| notif

    notif -->|"GET estado al reconectar"| api1
    notif -->|"GET estado al reconectar"| api2

    db --- vol
```

---

## Redes, almacenamiento y puertos
- **Red edge (bridge):** Conecta proxy, web, las réplicas de api y notificaciones.

- **Red backend (internal: true):** Red interna de Compose sin exposición externa. Conecta api, notificaciones, caja, cocina y db.

- **Único punto de entrada (proxy):** Publica ${APP_PORT:-8080}:${PROXY_PORT:-8080} en el host. Todos los flujos HTTP/REST y WebSocket del navegador pasan por aquí.

- **Escalado de API:** El servicio api se despliega con scale: ${API_REPLICAS:-2} (2 réplicas por defecto, modificable desde .env).

- **Persistencia (postgres_data):** Volumen nombrado montado en /var/lib/postgresql/data dentro del contenedor db. Sobrevive a docker compose down y a la recreación de contenedores.

- **Puertos y direcciones parametrizables:** Todos los puertos internos (PROXY_PORT, WEB_PORT, API_PORT, CAJA_PORT, COCINA_PORT, NOTIFICACIONES_PORT, DB_PORT) y nombres de host internos (API_HOST, WEB_HOST, CAJA_HOST, COCINA_HOST, NOTIFICACIONES_HOST, DB_HOST) se configuran mediante .env. Ningún servicio interno declara ports.

- **Mecanismos de comunicación:** El despliegue integra los tres mecanismos principales del sistema (REST, TCP y XML-RPC) junto con WebSocket para notificaciones en tiempo real hacia el navegador.

Las definiciones de contenedores, redes y volúmenes están en docker-compose.yml; el enrutamiento dinámico del proxy en proxy/nginx.conf.template y el servidor de interfaz en web/nginx.conf.template. Los escenarios de calidad asociados (QA-1 a QA-6) se detallan en escenarios_calidad.md.