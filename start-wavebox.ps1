[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"
$projectRoot = $PSScriptRoot
$panelUrl = "http://127.0.0.1:5173"
$startupTimeoutSeconds = 120

Set-Location -LiteralPath $projectRoot

Write-Host "Starting WaveBox services..."
& docker compose up -d --build
if ($LASTEXITCODE -ne 0) {
    throw "Docker Compose failed to start WaveBox (exit code $LASTEXITCODE)."
}

Write-Host "Waiting for the web panel at $panelUrl..."
$deadline = (Get-Date).AddSeconds($startupTimeoutSeconds)
$panelReady = $false

while ((Get-Date) -lt $deadline) {
    try {
        $response = Invoke-WebRequest -Uri $panelUrl -UseBasicParsing -TimeoutSec 3
        if ($response.StatusCode -ge 200 -and $response.StatusCode -lt 500) {
            $panelReady = $true
            break
        }
    }
    catch {
        # The frontend container can take a few seconds to become ready.
    }

    Start-Sleep -Seconds 1
}

if (-not $panelReady) {
    throw "The web panel did not become available within $startupTimeoutSeconds seconds. Check: docker compose logs frontend"
}

Write-Host "Opening WaveBox in the default browser..."
Start-Process $panelUrl
