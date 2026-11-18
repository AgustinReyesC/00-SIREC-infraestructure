# SIREC - Paso 2 de 2: iniciar (Windows). Requiere Docker Desktop corriendo.
# Levanta PostgreSQL, aplica los changesets de Liquibase, crea los usuarios
# de prueba, arranca backend y frontend en sus propias ventanas y abre el navegador.

. (Join-Path $PSScriptRoot 'comun.ps1')

Write-Host 'SIREC - Iniciar (paso 2 de 2)' -ForegroundColor White
Update-SessionPath

foreach ($path in @((Join-Path $Infra '.env'), (Join-Path $Backend '.env'), (Join-Path $Backend 'node_modules'), (Join-Path $Frontend 'node_modules'))) {
    if (-not (Test-Path $path)) { Stop-WithError "Falta $path. Ejecuta primero instalar.bat." }
}

# 1. Docker ------------------------------------------------------------------
Write-Step 'Esperando al motor de Docker'
$deadline = (Get-Date).AddMinutes(3)
while (-not (Test-DockerReady)) {
    if ((Get-Date) -gt $deadline) {
        Stop-WithError 'Docker no responde. Abre Docker Desktop, espera a que diga "Engine running" y vuelve a ejecutar iniciar.bat.'
    }
    Write-Info 'Docker todavía no está listo; reintento en 5 segundos...'
    Start-Sleep -Seconds 5
}
Write-Ok 'Docker está corriendo'

# 2. Base de datos -----------------------------------------------------------
Write-Step 'Levantando PostgreSQL y Redis'
if ((Invoke-Quiet docker @('network', 'inspect', 'sirec_network')) -ne 0) {
    Invoke-Native docker @('network', 'create', 'sirec_network') -What 'No se pudo crear la red sirec_network'
    Write-Ok 'Red sirec_network creada'
}
Invoke-Native docker @('compose', 'up', '-d') -WorkDir $Infra -What 'Falló docker compose up'

$db = Read-EnvFile (Join-Path $Infra '.env')
$deadline = (Get-Date).AddMinutes(2)
while ((Invoke-Quiet docker @('exec', 'SIREC_db', 'pg_isready', '-U', $db['POSTGRES_USER'], '-d', $db['POSTGRES_DB'])) -ne 0) {
    if ((Get-Date) -gt $deadline) { Stop-WithError 'PostgreSQL no arrancó. Revisa el contenedor SIREC_db en Docker Desktop.' }
    Start-Sleep -Seconds 2
}
Write-Ok 'PostgreSQL listo'

# 3. Esquema -----------------------------------------------------------------
Write-Step 'Aplicando changesets de Liquibase'
$liquibaseDir = Join-Path $Infra 'liquibase'
& docker run --rm --network sirec_network `
    --mount "type=bind,source=$liquibaseDir,target=/liquibase/project" `
    -w /liquibase/project $LiquibaseImage `
    --changelog-file=changelog/changelog-master.xml `
    "--url=jdbc:postgresql://SIREC_db:5432/$($db['POSTGRES_DB'])" `
    "--username=$($db['POSTGRES_USER'])" "--password=$($db['POSTGRES_PASSWORD'])" `
    --log-level=WARNING update
if ($LASTEXITCODE -ne 0) {
    Stop-WithError ('Liquibase no pudo actualizar la BD. Si el error dice "checksum", tu BD se creó con otra versión de los changesets: ' +
        'borra el contenedor SIREC_db y su volumen 00-sirec-infraestructure_postgres_data en Docker Desktop (pierdes los datos de desarrollo) y vuelve a ejecutar iniciar.bat.')
}
Write-Ok 'Esquema al día'

# 4. Usuarios de prueba ------------------------------------------------------
Write-Step 'Creando usuarios de prueba'
Invoke-Native npm.cmd @('run', '--silent', 'dev:seed-users') -WorkDir $Backend -What 'No se pudieron crear los usuarios de prueba'

# 5. Backend y frontend ------------------------------------------------------
Write-Step 'Arrancando backend y frontend'
$servers = @(
    @{ Name = 'SIREC backend';  Dir = $Backend;  Port = 3000; Cmd = 'npm run start:dev' },
    @{ Name = 'SIREC frontend'; Dir = $Frontend; Port = 5173; Cmd = 'npm run dev -- --port 5173 --strictPort' }
)
foreach ($server in $servers) {
    if (Test-Port $server.Port) {
        Write-Ok "$($server.Name) ya estaba corriendo en el puerto $($server.Port)"
        continue
    }
    Start-Process -FilePath 'cmd.exe' -WorkingDirectory $server.Dir `
        -ArgumentList '/k', "title $($server.Name) && $($server.Cmd)"
    Write-Ok "$($server.Name) se abrió en otra ventana (no la cierres mientras lo usas)"
}

Write-Info 'Esperando a que respondan...'
$deadline = (Get-Date).AddMinutes(3)
while (-not ((Test-Port 3000) -and (Test-Port 5173))) {
    if ((Get-Date) -gt $deadline) {
        Stop-WithError 'El backend o el frontend no arrancaron. Revisa los errores en sus ventanas.'
    }
    Start-Sleep -Seconds 2
}
Write-Ok 'Backend en http://localhost:3000 y frontend en http://localhost:5173'

Start-Process 'http://localhost:5173'

Write-Host ''
Write-Host 'SIREC está corriendo. Se abrió el navegador en http://localhost:5173' -ForegroundColor Green
Write-Host 'Para detenerlo, cierra las ventanas "SIREC backend" y "SIREC frontend".'
exit 0
