@echo off
chcp 65001 >nul
setlocal
set "ROOT=%~dp0"
set "PS=powershell"
where pwsh >nul 2>nul
if not errorlevel 1 set "PS=pwsh"

echo 停止 ontology-driven-dev ...
%PS% -NoProfile -ExecutionPolicy Bypass -File "%ROOT%Stop-Local.ps1"

echo.
pause
