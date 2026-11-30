# Escenarios de calidad para el despliegue

Estos escenarios se retoman de la documentación de despliegue de CampusBite. En el repositorio anterior estaban identificados como provisionales derivados de los requisitos, no como una lista previamente aprobada. Se conservan como base de verificación de esta entrega individual.

| ID | Estímulo y respuesta esperada | Atributo |
|---|---|---|
| QA-1 | Si el cliente repite una creación con la misma clave y el mismo contenido, la API devuelve el pedido existente con el mismo UUID. | Fiabilidad / idempotencia |
| QA-2 | Tras detener y recrear los contenedores sin borrar el volumen, un pedido previo sigue consultándose por UUID. | Persistencia |
| QA-3 | Desde el host solo se publica el puerto del proxy; los puertos de API, PostgreSQL, Caja, Cocina y notificaciones no están mapeados. | Seguridad / aislamiento |
| QA-4 | Si termina una réplica API durante una carga, la otra sigue aceptando solicitudes y los pedidos persistidos continúan consultables. | Disponibilidad |
| QA-5 | En el arranque, Compose espera a que las dependencias configuradas estén `healthy` antes de iniciar sus consumidores. | Disponibilidad / operabilidad |
| QA-6 | Si el navegador pierde WebSocket, el procesamiento del pedido no depende de esa conexión; al volver, puede consultar el estado oficial por REST. | Resiliencia del cliente |

Estos escenarios describen respuestas esperadas que deben contrastarse con la ejecución. En particular, QA-4 no implica que una `BackgroundTask` interrumpida se reencole; la limitación está explicada en [ADR-003](adr/ADR-003-escalabilidad.md) y [flujo y código](flujo_y_codigo.md).
