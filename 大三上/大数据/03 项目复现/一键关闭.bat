@echo off
chcp 65001 >nul
setlocal
set "ROOT=%~dp0"
set "PS=powershell"
where pwsh >nul 2>nul
if not errorlevel 1 set "PS=pwsh"

echo [1/2] 停止 Onto-Contract ...
%PS% -NoProfile -ExecutionPolicy Bypass -File "%ROOT%Onto-Contract\Stop-Local.ps1"
echo.
echo [2/2] 停止 ontology-driven-dev ...
%PS% -NoProfile -ExecutionPolicy Bypass -File "%ROOT%ontology-driven-dev\Stop-Local.ps1"

echo.
pause
