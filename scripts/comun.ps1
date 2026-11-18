# Funciones y rutas que comparten instalar.ps1 e iniciar.ps1 (Windows).

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

# Rutas: los tres repos viven uno junto al otro
$Infra    = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$Root     = Split-Path $Infra -Parent
$Backend  = Join-Path $Root '01-SIREC-backend-api'
$Frontend = Join-Path $Root '02-SIREC-frontend-ui'

$GitHubOwner = 'AgustinReyesC'
$WorkBranch  = 'ingSoftware'

# Credenciales de la BD de desarrollo: las mismas de liquibase/liquibase.properties
$DbUser = 'SIREC_app_user'
$DbPassword = 'SIREC_app_password'
$DbName = 'SIREC_db'

$LiquibaseImage = 'liquibase/liquibase:4.29.2'

function Write-Step([string]$Text) {
    Write-Host ''
    Write-Host "==> $Text" -ForegroundColor Cyan
}

function Write-Ok([string]$Text)   { Write-Host "    OK  $Text" -ForegroundColor Green }
function Write-Info([string]$Text) { Write-Host "    $Text" }
function Write-Warn([string]$Text) { Write-Host "    AVISO  $Text" -ForegroundColor Yellow }

function Stop-WithError([string]$Text) {
    Write-Host ''
    Write-Host "ERROR: $Text" -ForegroundColor Red
    exit 1
}

# Vuelve a leer el PATH del sistema (después de instalar algo con winget)
function Update-SessionPath {
    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user = [Environment]::GetEnvironmentVariable('Path', 'User')
    $extra = @(
        "$env:ProgramFiles\nodejs",
        "$env:ProgramFiles\Git\cmd",
        "$env:ProgramFiles\Docker\Docker\resources\bin",
        "$env:LOCALAPPDATA\Programs\DockerDesktop\resources\bin"
    ) -join ';'
    $env:Path = "$machine;$user;$extra"
}

function Test-Command([string]$Name) {
    return [bool](Get-Command $Name -ErrorAction SilentlyContinue)
}

# Ejecuta un programa externo y se detiene si falla
function Invoke-Native {
    param([string]$File, [string[]]$Arguments, [string]$WorkDir = $null, [string]$What)
    if ($WorkDir) { Push-Location $WorkDir }
    try {
        & $File @Arguments
        if ($LASTEXITCODE -ne 0) { Stop-WithError "$What (código $LASTEXITCODE)." }
    } finally {
        if ($WorkDir) { Pop-Location }
    }
}

function New-RandomSecret {
    $bytes = New-Object byte[] 32
    [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
    return -join ($bytes | ForEach-Object { $_.ToString('x2') })
}

# Lee un archivo .env como tabla (clave -> valor)
function Read-EnvFile([string]$Path) {
    $values = [ordered]@{}
    if (Test-Path $Path) {
        foreach ($line in Get-Content $Path) {
            if ($line -match '^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=(.*)$') { $values[$Matches[1]] = $Matches[2] }
        }
    }
    return $values
}

# Agrega al .env solo las claves que falten (no cambia las que ya existen)
function Set-EnvDefaults([string]$Path, [System.Collections.Specialized.OrderedDictionary]$Defaults, [string]$Header) {
    $label = "$(Split-Path (Split-Path $Path -Parent) -Leaf)\.env"
    $current = Read-EnvFile $Path
    $missing = @($Defaults.Keys | Where-Object { -not $current.Contains($_) })
    if (-not (Test-Path $Path)) {
        Set-Content -Path $Path -Value "# $Header" -Encoding ASCII
    }
    if ($missing.Count -eq 0) {
        Write-Ok "$label ya estaba completo"
        return
    }
    foreach ($key in $missing) { Add-Content -Path $Path -Value "$key=$($Defaults[$key])" -Encoding ASCII }
    Write-Ok "$label`: agregué $($missing -join ', ')"
}

# Revisa si algo escucha en el puerto, por IPv4 o IPv6
# (Vite escucha solo en ::1 cuando "localhost" resuelve a IPv6).
function Test-Port([int]$Port) {
    foreach ($address in @([System.Net.IPAddress]::Loopback, [System.Net.IPAddress]::IPv6Loopback)) {
        $client = New-Object System.Net.Sockets.TcpClient($address.AddressFamily)
        try {
            $task = $client.ConnectAsync($address, $Port)
            if ($task.Wait(500) -and $client.Connected) { return $true }
        } catch {
        } finally {
            $client.Dispose()
        }
    }
    return $false
}

# Ejecuta un programa sin mostrar su salida y regresa su código de salida.
# (En PowerShell 5.1, redirigir stderr con ErrorActionPreference=Stop lanza error.)
function Invoke-Quiet {
    param([string]$File, [string[]]$Arguments)
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & $File @Arguments *> $null
        return $LASTEXITCODE
    } catch {
        return 1
    } finally {
        $ErrorActionPreference = $previous
    }
}

function Test-DockerReady {
    if (-not (Test-Command 'docker')) { return $false }
    return (Invoke-Quiet docker @('info')) -eq 0
}
