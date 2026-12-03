$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$envPath = Join-Path $repoRoot '.env'

if (-not (Test-Path -LiteralPath $envPath)) {
    throw 'No existe .env. Ejecuta primero scripts/up.ps1.'
}

function Get-EnvValue {
    param([string]$Name, [string]$Default)
    $line = Get-Content -LiteralPath $envPath | Where-Object { $_ -match "^\s*$([regex]::Escape($Name))\s*=" } | Select-Object -Last 1
    if ($null -eq $line) { return $Default }
    $value = ($line -split '=', 2)[1].Trim()
    if ([string]::IsNullOrWhiteSpace($value)) { return $Default }
    return $value.Trim('"').Trim("'")
}

Push-Location $repoRoot
try {
    $appPort = [int](Get-EnvValue 'APP_PORT' '8080')
    $url = "http://127.0.0.1:$appPort"
    $cantidad = 16

    $apiContainers = @(docker compose ps -q api | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo consultar Docker Compose.' }
    if ($apiContainers.Count -lt 2) {
        throw "Se necesitan al menos dos réplicas API activas. Se encontraron $($apiContainers.Count). Revisa docker compose ps y API_REPLICAS."
    }

    $target = $apiContainers[0].Trim()
    $targetName = (docker inspect --format '{{.Name}}' $target).Trim().TrimStart('/')
    Write-Host "Se enviarán $cantidad pedidos a $url y se provocará una caída del proceso principal de $targetName ($target)." -ForegroundColor Cyan

    $job = Start-Job -ArgumentList $url, $cantidad -ScriptBlock {
        param($BaseUrl, $Count)
        for ($i = 1; $i -le $Count; $i++) {
            $payload = @{
                estudiante_id = "PRUEBA-CAIDA-$i"
                items = @(@{ producto_id = 'CAF-001'; cantidad = 1 })
            } | ConvertTo-Json -Depth 6 -Compress
            $key = [guid]::NewGuid().ToString()
            try {
                $response = Invoke-WebRequest -UseBasicParsing -Uri "$BaseUrl/pedidos" -Method Post -ContentType 'application/json' -Headers @{ 'Idempotency-Key' = $key } -Body $payload -TimeoutSec 10
                $data = $response.Content | ConvertFrom-Json
                [pscustomobject]@{ Numero = $i; HTTP = [int]$response.StatusCode; PedidoId = [string]$data.pedido_id; Error = '' }
            }
            catch {
                [pscustomobject]@{ Numero = $i; HTTP = 'ERROR'; PedidoId = ''; Error = $_.Exception.Message }
            }
            Start-Sleep -Milliseconds 200
        }
    }

    Start-Sleep -Milliseconds 700
    Write-Host "Provocando SIGKILL al PID 1 (proceso principal) del contenedor $targetName..." -ForegroundColor Yellow
    try {
        docker exec $target python -c "import os,signal; os.kill(1, signal.SIGKILL)" 2>$null
        $killCode = $LASTEXITCODE
        Write-Host "docker exec terminó con código $killCode (la terminación abrupta puede devolver un código distinto de cero)."
    }
    catch {
        Write-Host "La sesión docker exec terminó al caer el proceso, como se esperaba: $($_.Exception.Message)" -ForegroundColor Yellow
    }

    $null = Wait-Job -Job $job -Timeout 90
    if ($job.State -eq 'Running') {
        Stop-Job -Job $job
        throw 'La carga HTTP no terminó en 90 segundos.'
    }
    $results = @(Receive-Job -Job $job)
    Remove-Job -Job $job -Force

    $ok = @($results | Where-Object { $_.HTTP -eq 202 -or $_.HTTP -eq 200 })
    $errors = @($results | Where-Object { $_.HTTP -eq 'ERROR' -or ($_.HTTP -ne 200 -and $_.HTTP -ne 202) })
    Write-Host "Solicitudes completadas: $($results.Count); HTTP 202/200: $($ok.Count); errores/otros códigos: $($errors.Count)." -ForegroundColor Cyan
    $results | Format-Table Numero, HTTP, PedidoId, Error -AutoSize

    Write-Host 'Esperando la recuperación automática de la réplica...' -ForegroundColor Cyan
    $recovered = $false
    for ($attempt = 1; $attempt -le 45; $attempt++) {
        $state = (docker inspect --format '{{.State.Status}}' $target 2>$null | Out-String).Trim()
        $health = (docker inspect --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}no-healthcheck{{end}}' $target 2>$null | Out-String).Trim()
        if ($state -eq 'running' -and ($health -eq 'healthy' -or $health -eq 'no-healthcheck')) {
            $recovered = $true
            break
        }
        Start-Sleep -Seconds 2
    }

    docker compose ps
    if ($recovered) {
        $restartCount = (docker inspect --format '{{.RestartCount}}' $target 2>$null | Out-String).Trim()
        Write-Host "PASS: $targetName volvió a estar $state / $health sin ejecutar docker compose up manualmente. RestartCount=$restartCount" -ForegroundColor Green
    }
    else {
        Write-Host "FAIL: la réplica no llegó a estar healthy dentro de 90 segundos. Estado=$state; health=$health" -ForegroundColor Red
    }

    Start-Sleep -Seconds 6
    Write-Host 'Estados finales de los pedidos aceptados (no asumir que todos terminan LISTO):' -ForegroundColor Cyan
    foreach ($item in $ok) {
        if ([string]::IsNullOrWhiteSpace($item.PedidoId)) { continue }
        try {
            $pedido = Invoke-RestMethod -Uri "$url/pedidos/$($item.PedidoId)" -TimeoutSec 5
            Write-Host "$($item.PedidoId) -> $($pedido.estado)"
        }
        catch {
            Write-Host "$($item.PedidoId) -> no se pudo consultar: $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }

    try {
        $null = Invoke-RestMethod -Uri "$url/health" -TimeoutSec 5
        Write-Host 'PASS: el proxy y la API siguen respondiendo después de la caída.' -ForegroundColor Green
    }
    catch {
        Write-Host "FAIL: el healthcheck del proxy no respondió: $($_.Exception.Message)" -ForegroundColor Red
    }

    Write-Host 'Interpreta los pedidos que queden RECIBIDO/PENDIENTE_CAJA/EN_PREPARACION: las BackgroundTasks no son una cola durable y no se reencolan automáticamente.' -ForegroundColor Yellow
    if (-not $recovered) { exit 1 }
}
finally {
    Pop-Location
}
