# Pruebas automatizadas

Las pruebas están en `pruebas/`. Los nombres siguientes corresponden a funciones/clases reales del repositorio.

| Archivo | Qué verifica |
|---|---|
| `test_api_rest.py` | Creación REST y código HTTP; misma clave idempotente devuelve el mismo pedido; misma clave con datos distintos da conflicto; validación de catálogo/cantidad; consulta por UUID y 404; estadísticas y rango de fechas; transiciones válidas, saltos inválidos y repetición sin cambio; programación única del coordinador; notificación inicial. Usa `TestClient` y sustituye coordinador/notificador para aislar la API. |
| `test_coordinador.py` | Flujo completo simulado; rechazo y timeout de Caja; timeout/error de Cocina; reanudación de estados pendientes; no reprocesar estados finales; recuperar preparación sin repetir venta; listar recuperables y evitar procesamiento simultáneo. |
| `test_caja_tcp.py` | Protocolo TCP real en servidor de prueba: venta y comprobante en centavos; idempotencia de operación; conflicto al reusar ID con contenido distinto; JSON/importe inválido; servidor sobrevive a cliente desconectado; conexión a puerto cerrado. |
| `test_rpc_cocina.py` | XML-RPC en servidor local: preparación, idempotencia secuencial y concurrente, pedido inconsistente, validación, error simulado, consulta de estado, cliente RPC y timeout/servicio no disponible. En el caso integrado el servidor de Cocina es real, pero Caja y notificación se sustituyen con funciones falsas. |
| `test_notificaciones_cliente.py` | Construcción de evento WebSocket, envío exitoso con conexión simulada y fallo del servicio sin propagar una excepción al procesamiento. |
| `test_websocket_notificaciones.py` | Enrutamiento de eventos a estudiantes conectados al UUID correcto y recuperación del estado desde REST cuando el caché WebSocket está vacío. Usa `TestClient` y REST simulado en recuperación. |

## Ejecución local

Con Python instalado y desde la raíz:

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
Remove-Item Env:DB_HOST -ErrorAction SilentlyContinue
python -m pytest pruebas -q
```

La variable `DB_HOST` debe estar vacía para probar el almacén en memoria; `.env` de Compose no se carga automáticamente al ejecutar `pytest` desde PowerShell. Las pruebas unitarias no sustituyen las pruebas de despliegue de contenedores descritas en `docs/evidencias/`.

La suite no es una prueba de integración con el PostgreSQL de Compose ni valida por sí sola los puertos publicados, el volumen, la política de reinicio o el proxy balanceando dos API; esas comprobaciones requieren la ejecución del despliegue.
