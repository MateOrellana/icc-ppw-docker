$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$envPath = Join-Path $repoRoot '.env'

function New-DatabasePassword {
    $bytes = New-Object byte[] 32
    $random = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try { $random.GetBytes($bytes) }
    finally { $random.Dispose() }
    return [BitConverter]::ToString($bytes).Replace('-', '').ToLowerInvariant()
}

if (-not (Test-Path -LiteralPath $envPath)) {
    $password = New-DatabasePassword
    $contents = @(
        'APP_PORT=8080'
        'PROXY_PORT=8080'
        'WEB_PORT=8080'
        'API_REPLICAS=2'
        'API_HOST=api'
        'API_PORT=8000'
        'WEB_HOST=web'
        'CAJA_HOST=caja'
        'CAJA_PORT=9001'
        'COCINA_HOST=cocina'
        'COCINA_PORT=9002'
        'NOTIFICACIONES_HOST=notificaciones'
        'NOTIFICACIONES_PORT=9003'
        'DB_HOST=db'
        'DB_PORT=5432'
        'DB_NAME=campusbite'
        'DB_USER=campusbite'
        "DB_PASSWORD=$password"
        'DB_CONNECT_TIMEOUT_SECONDS=5'
        'COCINA_PREPARACION_SEGUNDOS=2'
        'TCP_TIMEOUT_SECONDS=3'
        'TCP_MAX_MESSAGE_BYTES=65536'
        'RPC_TIMEOUT_SECONDS=15'
        'NOTIFICACIONES_WS_TIMEOUT_SECONDS=3'
    ) -join "`n"
    [System.IO.File]::WriteAllText($envPath, "$contents`n", [System.Text.UTF8Encoding]::new($false))
    Write-Host 'Se creó .env con una contraseña aleatoria local (no se sube a Git).'
}
else {
    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($line in [System.IO.File]::ReadAllLines($envPath)) { $lines.Add($line) }
    $passwordIndex = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^\s*DB_PASSWORD\s*=') { $passwordIndex = $i; break }
    }
    if ($passwordIndex -lt 0 -or $lines[$passwordIndex] -match '^\s*DB_PASSWORD\s*=\s*$') {
        $password = New-DatabasePassword
        if ($passwordIndex -lt 0) { $lines.Add("DB_PASSWORD=$password") }
        else { $lines[$passwordIndex] = "DB_PASSWORD=$password" }
        [System.IO.File]::WriteAllLines($envPath, $lines, [System.Text.UTF8Encoding]::new($false))
        Write-Host 'Se generó DB_PASSWORD porque estaba ausente o vacío en .env.'
    }
}

Push-Location $repoRoot
try {
    docker compose up --build --detach --wait
    $code = $LASTEXITCODE
    if ($code -ne 0) { throw "docker compose terminó con código $code." }
    $appPort = '8080'
    $appLine = Get-Content -LiteralPath $envPath | Where-Object { $_ -match '^\s*APP_PORT\s*=' } | Select-Object -Last 1
    if ($appLine) { $appPort = ($appLine -split '=', 2)[1].Trim() }
    Write-Host "CampusBite está disponible en http://localhost:$appPort"
}
finally {
    Pop-Location
}
