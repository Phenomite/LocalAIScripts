@echo off
setlocal
where pwsh >nul 2>nul
if not errorlevel 1 (
    pwsh -NoProfile -ExecutionPolicy Bypass -File "%~dp0maya-launch.ps1" %*
    exit /b %errorlevel%
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0maya-launch.ps1" %*
exit /b %errorlevel%
