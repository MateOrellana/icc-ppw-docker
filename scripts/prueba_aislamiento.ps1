$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$envPath = Join-Path $repoRoot '.env'

if (-not (Test-Path -LiteralPath $envPath)) {
    throw 'No existe .env. Primero ejecuta scripts/up.ps1 para generar la configuración local.'
}

function Get-EnvValue {
    param([string]$Name, [string]$Default)
    $line = Get-Content -LiteralPath $envPath | Where-Object { $_ -match "^\s*$([regex]::Escape($Name))\s*=" } | Select-Object -Last 1
    if ($null -eq $line) { return $Default }
    $value = ($line -split '=', 2)[1].Trim()
    if ($value.StartsWith('"') -and $value.EndsWith('"')) { $value = $value.Trim('"') }
    if ($value.StartsWith("'") -and $value.EndsWith("'")) { $value = $value.Trim("'") }
    if ([string]::IsNullOrWhiteSpace($value)) { return $Default }
    return $value
}

function Test-LocalTcpPort {
    param([int]$Port)
    $client = [System.Net.Sockets.TcpClient]::new()
    try {
        $async = $client.BeginConnect('127.0.0.1', $Port, $null, $null)
        if (-not $async.AsyncWaitHandle.WaitOne(800)) { return $false }
        $client.EndConnect($async)
        return $true
    }
    catch { return $false }
    finally { $client.Dispose() }
}

$appPort = [int](Get-EnvValue 'APP_PORT' '8080')
$internalServices = @(
    @{ Name = 'API REST'; Key = 'API_PORT'; Default = '8000' },
    @{ Name = 'PostgreSQL'; Key = 'DB_PORT'; Default = '5432' },
    @{ Name = 'Caja TCP'; Key = 'CAJA_PORT'; Default = '9001' },
    @{ Name = 'Cocina XML-RPC'; Key = 'COCINA_PORT'; Default = '9002' },
    @{ Name = 'Notificaciones WebSocket'; Key = 'NOTIFICACIONES_PORT'; Default = '9003' },
    @{ Name = 'Web estática'; Key = 'WEB_PORT'; Default = '8080' }
)

Write-Host "Probando aislamiento desde el host 127.0.0.1. Puerto público del proxy: $appPort" -ForegroundColor Cyan
$failures = 0
foreach ($service in $internalServices) {
    $port = [int](Get-EnvValue $service.Key $service.Default)
    if ($port -eq $appPort) {
        Write-Host "SKIP $($service.Name) puerto $port: coincide con APP_PORT; no se puede distinguir del proxy desde el host." -ForegroundColor Yellow
        continue
    }
    if (Test-LocalTcpPort $port) {
        Write-Host "FAIL $($service.Name) responde en 127.0.0.1:$port. Comprueba que no se haya publicado ese puerto y que no sea otro proceso local." -ForegroundColor Red
        $failures++
    }
    else {
        Write-Host "PASS $($service.Name) no es accesible desde 127.0.0.1:$port" -ForegroundColor Green
    }
}

try {
    $health = Invoke-WebRequest -UseBasicParsing -Uri "http://127.0.0.1:$appPort/health" -TimeoutSec 5
    if ($health.StatusCode -ge 200 -and $health.StatusCode -lt 300) {
        Write-Host "PASS Proxy responde en http://127.0.0.1:$appPort/health (HTTP $($health.StatusCode))" -ForegroundColor Green
    }
    else {
        Write-Host "FAIL Proxy devolvió HTTP $($health.StatusCode)" -ForegroundColor Red
        $failures++
    }
}
catch {
    Write-Host "FAIL No se pudo consultar el healthcheck del proxy: $($_.Exception.Message)" -ForegroundColor Red
    $failures++
}

if ($failures -gt 0) {
    Write-Host "Resultado: $failures comprobación(es) fallida(s)." -ForegroundColor Red
    exit 1
}
Write-Host 'Resultado: aislamiento verificado para los puertos comprobados.' -ForegroundColor Green
