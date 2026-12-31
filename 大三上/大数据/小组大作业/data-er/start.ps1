# 一键启动：右键“使用 PowerShell 运行”，或在窗口里执行 .\start.ps1。Windows 自带的 PowerShell 5.1 和 PowerShell 7 都能用
Set-Location $PSScriptRoot
docker compose up -d
if ($LASTEXITCODE) { Write-Host "Docker 没启动成功：先打开 Docker Desktop，等左下角变绿再试"; Read-Host; exit 1 }
Write-Host "等待 Flink 和 MySQL 就绪"
for ($i = 0; $i -lt 60; $i++) {
  try { Invoke-RestMethod http://127.0.0.1:8083/v1/info -TimeoutSec 2 | Out-Null; $m = docker compose exec -T mysql mysqladmin ping "-h127.0.0.1" -uroot -per_root_local 2>$null; if ($m -match "alive") { break } } catch {}
  Start-Sleep 2
}
# 浏览器由 run.py 在网页服务起来后打开
python run.py --open
if ($LASTEXITCODE) { Write-Host "网页服务没启动成功，原因见上面几行"; Read-Host }
