@echo off
rem SIREC - Paso 2 de 2 (con Docker Desktop corriendo): levanta la base de
rem datos, aplica Liquibase, crea los usuarios de prueba, arranca backend y
rem frontend y abre el navegador.
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\iniciar.ps1"
set "RESULT=%ERRORLEVEL%"
echo.
pause
exit /b %RESULT%
