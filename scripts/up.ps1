$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
$envPath = Join-Path $repoRoot ".env"

if (-not (Test-Path -LiteralPath $envPath)) {
    $bytes = New-Object byte[] 32
    $random = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        $random.GetBytes($bytes)
    }
    finally {
        $random.Dispose()
    }
    $password = [BitConverter]::ToString($bytes).Replace("-", "").ToLowerInvariant()
    $contents = @(
        "APP_PORT=8080"
        "API_PORT=8000"
        "DB_NAME=campusbite"
        "DB_USER=campusbite"
        "DB_PASSWORD=$password"
        "DB_HOST=db"
        "DB_PORT=5432"
        "DB_CONNECT_TIMEOUT_SECONDS=5"
        "CAJA_PORT=9001"
        "COCINA_PORT=9002"
        "COCINA_PREPARACION_SEGUNDOS=2"
        "NOTIFICACIONES_PORT=9003"
        "TCP_TIMEOUT_SECONDS=3"
        "TCP_MAX_MESSAGE_BYTES=65536"
        "RPC_TIMEOUT_SECONDS=15"
        "NOTIFICACIONES_WS_TIMEOUT_SECONDS=3"
    ) -join "`n"
    [System.IO.File]::WriteAllText(
        $envPath,
        "$contents`n",
        [System.Text.UTF8Encoding]::new($false)
    )
    Write-Host "Se creó .env con credenciales locales ignoradas por Git."
}

Push-Location $repoRoot
try {
    docker compose up --build --detach --wait
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    Write-Host "CampusBite está disponible en http://localhost:$((Get-Content $envPath | Where-Object { $_ -match '^APP_PORT=' }) -replace '^APP_PORT=', '')"
}
finally {
    Pop-Location
}
