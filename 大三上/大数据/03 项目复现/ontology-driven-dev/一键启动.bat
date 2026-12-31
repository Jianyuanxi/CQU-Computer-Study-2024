@echo off
chcp 65001 >nul
setlocal
set "ROOT=%~dp0"
set "PS=powershell"
where pwsh >nul 2>nul
if not errorlevel 1 set "PS=pwsh"

echo 启动 ontology-driven-dev ...
%PS% -NoProfile -ExecutionPolicy Bypass -File "%ROOT%Start-Local.ps1"

timeout /t 5 /nobreak >nul
start "" http://127.0.0.1:5051

echo.
echo ontology-driven-dev  http://127.0.0.1:5051
echo 用完后双击「一键关闭.bat」停止服务。
echo.
pause
