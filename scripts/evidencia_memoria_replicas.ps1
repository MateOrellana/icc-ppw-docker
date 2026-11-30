$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
$hadDbHost = Test-Path Env:DB_HOST
$originalDbHost = $env:DB_HOST

Push-Location $repoRoot
try {
    # DB_HOST vacío activa el almacén en memoria por proceso.
    $env:DB_HOST = ""
    docker compose up --build --detach --wait api
    if ($LASTEXITCODE -ne 0) { throw "No se pudieron iniciar las réplicas API en modo memoria." }

    $replicas = @(docker compose ps -q api)
    if ($replicas.Count -lt 2) { throw "Se esperaban dos réplicas API; se encontraron $($replicas.Count)." }
    $api1 = $replicas[0]
    $api2 = $replicas[1]

    $compose = docker compose config --format json | ConvertFrom-Json
    $apiPort = $compose.services.api.command[5]
    $body = '{"estudiante_id":"EST-MEMORIA","items":[{"producto_id":"CAF-001","cantidad":1}]}'
    $key = [guid]::NewGuid().ToString()
    $python = @'
import json, sys, urllib.request
port, body, key = sys.argv[1:]
request = urllib.request.Request(
    f"http://127.0.0.1:{port}/pedidos",
    data=body.encode(),
    headers={"Content-Type": "application/json", "Idempotency-Key": key},
    method="POST",
)
with urllib.request.urlopen(request, timeout=5) as response:
    print(json.load(response)["pedido_id"])
'@

    $pedido1 = (docker exec $api1 python -c $python $apiPort $body $key).Trim()
    if ($LASTEXITCODE -ne 0) { throw "Falló el POST en la primera réplica." }
    $pedido2 = (docker exec $api2 python -c $python $apiPort $body $key).Trim()
    if ($LASTEXITCODE -ne 0) { throw "Falló el POST en la segunda réplica." }

    if ($pedido1 -eq $pedido2) {
        throw "Los UUID coincidieron ($pedido1); revisar que DB_HOST esté vacío en ambas réplicas."
    }
    Write-Host "Demostración de memoria: la misma clave produjo UUID distintos en las dos réplicas."
    Write-Host "Réplica 1: $pedido1"
    Write-Host "Réplica 2: $pedido2"
}
finally {
    if ($hadDbHost) {
        $env:DB_HOST = $originalDbHost
    }
    else {
        Remove-Item Env:DB_HOST -ErrorAction SilentlyContinue
    }
    # Recreate las API con el valor normal de DB_HOST tomado de .env.
    docker compose up --build --detach --wait api
    Pop-Location
}
