[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"
$projectRoot = $PSScriptRoot
$panelUrl = "http://127.0.0.1:5173"
$startupTimeoutSeconds = 120

function Test-DockerLinuxEngine {
    # Windows PowerShell can turn redirected native stderr into an error record.
    $ErrorActionPreference = "Continue"
    $engineType = & docker info --format '{{.OSType}}' 2>$null
    return ($LASTEXITCODE -eq 0 -and $engineType -eq "linux")
}

Set-Location -LiteralPath $projectRoot

$dockerCli = Get-Command docker.exe -CommandType Application -ErrorAction SilentlyContinue
if (-not $dockerCli) {
    throw "Docker CLI was not found. Install Docker Desktop and make sure docker.exe is on PATH."
}

if (-not (Test-DockerLinuxEngine)) {
    if (-not (Get-Process -Name "Docker Desktop" -ErrorAction SilentlyContinue)) {
        # Docker Desktop puts docker.exe under resources\bin in both install modes.
        $dockerInstallRoot = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $dockerCli.Source))
        $dockerDesktop = Join-Path $dockerInstallRoot "Docker Desktop.exe"
        if (-not (Test-Path -LiteralPath $dockerDesktop -PathType Leaf)) {
            $dockerDesktop = Join-Path $env:ProgramFiles "Docker\Docker\Docker Desktop.exe"
        }
        if (-not (Test-Path -LiteralPath $dockerDesktop -PathType Leaf)) {
            throw "Docker Desktop was not found. Start your Linux Docker engine and run this launcher again."
        }

        Write-Host "Starting Docker Desktop..."
        Start-Process -FilePath $dockerDesktop -WindowStyle Hidden
    }

    Write-Host "Waiting for the Docker Linux engine..."
    $dockerDeadline = (Get-Date).AddSeconds($startupTimeoutSeconds)
    while (-not (Test-DockerLinuxEngine)) {
        if ((Get-Date) -ge $dockerDeadline) {
            throw "Docker Linux engine did not become ready within $startupTimeoutSeconds seconds. Open Docker Desktop, check that it is using Linux containers, and run this launcher again."
        }
        Start-Sleep -Seconds 2
    }
}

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
