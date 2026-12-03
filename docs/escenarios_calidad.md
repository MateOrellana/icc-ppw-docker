# Escenarios de calidad para el despliegue

Los siguientes escenarios de calidad definen el comportamiento verificable de CampusBite en su despliegue contenedorizado y se vinculan directamente con las decisiones documentadas en los tres ADR (`ADR-001`, `ADR-002` y `ADR-003`).

| ID | Estímulo y respuesta esperada | Atributo | ADRs relacionados |
|---|---|---|---|
| **QA-1** | Si un cliente repite la creación de un pedido con la misma `Idempotency-Key` y el mismo contenido a través del proxy (pudiendo caer en cualquiera de las réplicas de la API), el sistema devuelve HTTP `200` con el pedido existente y el mismo UUID, sin duplicar registros. | Fiabilidad / Idempotencia | ADR-001, ADR-003 |
| **QA-2** | Tras detener y eliminar los contenedores con `docker compose down` (sin borrar volúmenes) y volver a levantar el sistema, cualquier pedido registrado previamente sigue siendo consultable por su UUID con su estado y total intactos. | Persistencia / Durabilidad | ADR-001, ADR-003 |
| **QA-3** | Desde el equipo anfitrión solo responde el puerto publicado del proxy (`APP_PORT`); los puertos de PostgreSQL, API directa, Caja, Cocina, Web y Notificaciones no están publicados y rechazan conexiones externas. | Seguridad / Aislamiento | ADR-002 |
| **QA-4** | Si una réplica de la API cae abruptamente mientras se reciben pedidos, la réplica restante continúa atendiendo nuevas solicitudes, los pedidos guardados en PostgreSQL siguen consultables y Docker reinicia automáticamente el contenedor caído. | Disponibilidad / Tolerancia a fallos | ADR-001, ADR-003 |
| **QA-5** | Al levantar el sistema desde un clon limpio con un solo comando, Compose espera a que los healthchecks de cada dependencia (`db`, `caja`, `cocina`, `api`, `notificaciones`, `web`) estén en estado `healthy` antes de iniciar sus consumidores. | Disponibilidad / Operabilidad | ADR-002 |
| **QA-6** | Si el navegador pierde la conexión WebSocket, el procesamiento del pedido en el backend continúa sin verse afectado y el cliente puede reconectarse por el mismo origen del proxy o consultar el estado oficial por REST. | Resiliencia del cliente | ADR-002, ADR-003 |

**Nota sobre el alcance de QA-4:** La disponibilidad de la API para nuevas peticiones y el reinicio automático del contenedor (`restart: unless-stopped`) no implican reencolamiento automático de una `BackgroundTask` que ya estaba en ejecución al morir el proceso. La limitación está explicada en [ADR-003](adr/ADR-003-escalabilidad.md) y [flujo y código](flujo_y_codigo.md).
