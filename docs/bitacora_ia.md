# Bitácora de uso de IA

| Fecha | Herramienta | Uso | Revisión/responsabilidad humana |
|---|---|---|---|
| 2026-11-30 | OpenAI Codex | Asistencia conversacional para interpretar los errores de Docker Compose/Nginx reportados por el responsable y orientar las comprobaciones manuales. | El responsable ejecutó los comandos en su equipo, corrigió la directiva duplicada y compartió la salida real de `nginx -t`. |
| 2026-11-30 | OpenAI Codex | Revisión del código fuente, `docker-compose.yml`, Dockerfiles, scripts y pruebas; redacción del README, diagrama, escenarios, tres ADR, resumen de flujo/código, guía de pruebas y este registro. | En esta intervención Codex modificó documentación solamente y no ejecutó la suite ni el daemon Docker. El responsable contrasta los documentos, adjunta evidencia de ejecución y decide el alcance respecto al requisito de tres mecanismos. |

La revisión de Docker desde el entorno de Codex no pudo consultar el daemon local: el acceso al named pipe de Docker Desktop fue denegado. Por tanto, no se generaron resultados nuevos de pruebas ni evidencias de contenedores; el registro incluye únicamente la salida de Nginx que compartió el responsable y su confirmación de que las comprobaciones posteriores finalizaron bien.
