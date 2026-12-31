Set-Location (Split-Path $PSScriptRoot)
docker compose stop
Write-Host "已停止。下次双击 启动.bat"
Start-Sleep 3
