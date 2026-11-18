@echo off
rem SIREC - Paso 1 de 2: instala lo necesario (Git, Node.js, Docker Desktop),
rem trae los repos, crea los .env e instala dependencias. Despues: abre
rem Docker Desktop y ejecuta iniciar.bat
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\instalar.ps1"
set "RESULT=%ERRORLEVEL%"
echo.
pause
exit /b %RESULT%
