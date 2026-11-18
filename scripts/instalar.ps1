# SIREC - Paso 1 de 2: instalación (Windows).
# Instala lo que falte (Git, Node.js LTS, Docker Desktop), trae los repos,
# crea los archivos .env e instala las dependencias de npm.
# Se puede correr varias veces: lo que ya está, lo deja como está.

. (Join-Path $PSScriptRoot 'comun.ps1')

Write-Host 'SIREC - Instalación (paso 1 de 2)' -ForegroundColor White
Write-Info "Carpeta de trabajo: $Root"

# 1. Programas necesarios --------------------------------------------------
Write-Step 'Revisando programas (Git, Node.js, Docker Desktop)'
Update-SessionPath

$programs = @(
    @{ Command = 'git';    Id = 'Git.Git';              Name = 'Git' },
    @{ Command = 'node';   Id = 'OpenJS.NodeJS.LTS';    Name = 'Node.js LTS' },
    @{ Command = 'docker'; Id = 'Docker.DockerDesktop'; Name = 'Docker Desktop' }
)
$missing = @($programs | Where-Object { -not (Test-Command $_.Command) })

foreach ($program in $programs) {
    if (Test-Command $program.Command) { Write-Ok "$($program.Name) ya está instalado" }
}

if ($missing.Count -gt 0) {
    if (-not (Test-Command 'winget')) {
        $names = ($missing | ForEach-Object { $_.Name }) -join ', '
        Stop-WithError "Falta instalar $names y este Windows no tiene winget. Instala 'App Installer' desde Microsoft Store y vuelve a ejecutar instalar.bat."
    }
    foreach ($program in $missing) {
        Write-Info "Instalando $($program.Name) con winget (puede pedir permiso de administrador)..."
        & winget install --id $program.Id -e --silent --accept-package-agreements --accept-source-agreements --disable-interactivity
        if ($LASTEXITCODE -ne 0) { Stop-WithError "No se pudo instalar $($program.Name)." }
        Write-Ok "$($program.Name) instalado"
    }
    Update-SessionPath
}

foreach ($program in $programs) {
    if (-not (Test-Command $program.Command)) {
        Stop-WithError "$($program.Name) se instaló pero Windows todavía no lo encuentra. Cierra esta ventana, abre una nueva y vuelve a ejecutar instalar.bat (si es Docker Desktop, puede que necesites reiniciar el equipo)."
    }
}

# 2. Repositorios ------------------------------------------------------------
Write-Step 'Revisando los repositorios'
foreach ($repo in @(@{ Path = $Backend; Name = '01-SIREC-backend-api' }, @{ Path = $Frontend; Name = '02-SIREC-frontend-ui' })) {
    if (Test-Path (Join-Path $repo.Path '.git')) {
        Write-Ok "$($repo.Name) ya está en $($repo.Path)"
        continue
    }
    if (Test-Path $repo.Path) {
        Stop-WithError "La carpeta $($repo.Path) existe pero no es un repositorio git. Muévela o bórrala y vuelve a ejecutar instalar.bat."
    }
    $url = "https://github.com/$GitHubOwner/$($repo.Name).git"
    Write-Info "Clonando $url ..."
    Invoke-Native git @('clone', $url, $repo.Path) -What "No se pudo clonar $($repo.Name)"
    if ((Invoke-Quiet git @('-C', $repo.Path, 'ls-remote', '--exit-code', '--heads', 'origin', $WorkBranch)) -eq 0) {
        Invoke-Native git @('-C', $repo.Path, 'switch', $WorkBranch) -What "No se pudo cambiar a la rama $WorkBranch"
        Write-Ok "$($repo.Name) clonado en la rama $WorkBranch"
    } else {
        Write-Warn "$($repo.Name) no tiene la rama $WorkBranch en GitHub; se quedó en la rama principal."
    }
}

foreach ($repo in @($Infra, $Backend, $Frontend)) {
    $branch = (& git -C $repo branch --show-current)
    if ($branch -ne $WorkBranch) {
        Write-Warn "$(Split-Path $repo -Leaf) está en la rama '$branch', no en '$WorkBranch'."
    }
}

# 3. Archivos .env -------------------------------------------------------------
Write-Step 'Creando archivos de configuración (.env)'
$infraEnv = [ordered]@{
    POSTGRES_USER     = $DbUser
    POSTGRES_PASSWORD = $DbPassword
    POSTGRES_DB       = $DbName
    POSTGRES_PORT     = '5432'
    REDIS_PORT        = '6379'
}
Set-EnvDefaults (Join-Path $Infra '.env') $infraEnv 'Desarrollo local (no se sube a git)'

$dbValues = Read-EnvFile (Join-Path $Infra '.env')
$backendEnv = [ordered]@{
    DB_HOST          = 'localhost'
    DB_PORT          = $dbValues['POSTGRES_PORT']
    DB_USERNAME      = $dbValues['POSTGRES_USER']
    DB_PASSWORD      = $dbValues['POSTGRES_PASSWORD']
    DB_NAME          = $dbValues['POSTGRES_DB']
    JWT_SECRET       = (New-RandomSecret)
    JWT_EXPIRATION   = '1d'
    FILE_STORAGE_DIR = 'uploads'
    CORS_ORIGIN      = 'http://localhost:5173'
}
Set-EnvDefaults (Join-Path $Backend '.env') $backendEnv 'Desarrollo local (no se sube a git)'

$frontendEnv = [ordered]@{ VITE_API_URL = 'http://localhost:3000' }
Set-EnvDefaults (Join-Path $Frontend '.env') $frontendEnv 'Configuración del frontend'

# 4. Dependencias de npm ------------------------------------------------------
Write-Step 'Instalando dependencias del backend (npm ci)'
Invoke-Native npm.cmd @('ci', '--no-audit', '--no-fund') -WorkDir $Backend -What 'Falló npm ci en el backend'
Write-Ok 'Dependencias del backend listas'

Write-Step 'Instalando dependencias del frontend (npm ci)'
Invoke-Native npm.cmd @('ci', '--no-audit', '--no-fund') -WorkDir $Frontend -What 'Falló npm ci en el frontend'
Write-Ok 'Dependencias del frontend listas'

# Listo ----------------------------------------------------------------------
Write-Host ''
Write-Host 'Instalación terminada.' -ForegroundColor Green
Write-Host ''
Write-Host 'Siguiente paso:'
Write-Host '  1. Abre Docker Desktop y espera a que diga que el motor está corriendo (Engine running).'
Write-Host '  2. Ejecuta iniciar.bat'
if (-not (Test-DockerReady)) {
    Write-Host ''
    Write-Warn 'Docker todavía no está corriendo. Si lo acabas de instalar, ábrelo una vez y acepta sus términos (puede pedir reiniciar).'
}
exit 0
