$ErrorActionPreference = 'Stop'
$runtimeDir = Join-Path $PSScriptRoot '.local'
$pythonPath = Join-Path $PSScriptRoot '.venv\Scripts\python.exe'
# Portable runtime (USB copy): ..\runtime holds its own Python and packages, so no install is needed on the host PC.
$portable = Join-Path (Split-Path $PSScriptRoot -Parent) 'runtime'
if (Test-Path -LiteralPath (Join-Path $portable 'python\python.exe')) {
    $pythonPath = Join-Path $portable 'python\python.exe'
    $env:PYTHONPATH = Join-Path $portable 'libs-odd'
}
$runnerPath = Join-Path $PSScriptRoot 'run_local.py'
$statePath = Join-Path $runtimeDir 'server.json'
New-Item -ItemType Directory -Path $runtimeDir -Force | Out-Null
if (Test-Path -LiteralPath $statePath) {
    $state = Get-Content -LiteralPath $statePath -Encoding UTF8 -Raw | ConvertFrom-Json
    $existing = Get-Process -Id $state.pid -ErrorAction SilentlyContinue
    if ($existing -and $existing.StartTime.ToUniversalTime().Ticks -eq ([datetime]$state.started).ToUniversalTime().Ticks) {
        Write-Output '服务已启动：http://127.0.0.1:5051'
        exit 0
    }
}
if (Get-NetTCPConnection -State Listen -LocalPort 5051 -ErrorAction SilentlyContinue) {
    throw '5051 端口已被其他进程占用。'
}
if (!(Test-Path -LiteralPath $pythonPath)) { throw '缺少 .venv Python 环境。请按部署说明重新安装依赖。' }
$process = Start-Process -FilePath $pythonPath -ArgumentList @('-u', ('"' + $runnerPath + '"')) -WorkingDirectory $PSScriptRoot -WindowStyle Hidden -RedirectStandardOutput (Join-Path $runtimeDir 'server.stdout.log') -RedirectStandardError (Join-Path $runtimeDir 'server.stderr.log') -PassThru
@{ pid = $process.Id; started = $process.StartTime.ToUniversalTime().ToString('o'); runner = $runnerPath; python = $pythonPath } | ConvertTo-Json | Set-Content -LiteralPath $statePath -Encoding UTF8
for ($attempt = 0; $attempt -lt 30; $attempt++) {
    if ($process.HasExited) { throw '服务启动失败，请查看 .local/server.stderr.log。' }
    try {
        $health = Invoke-RestMethod -Uri 'http://127.0.0.1:5051/api/health' -TimeoutSec 2
        if ($health.success) { Write-Output '启动成功：http://127.0.0.1:5051'; exit 0 }
    } catch {}
    Start-Sleep -Seconds 1
}
throw '启动超时，请查看 .local 中的日志；可执行 Stop-Local.ps1 停止服务。'
