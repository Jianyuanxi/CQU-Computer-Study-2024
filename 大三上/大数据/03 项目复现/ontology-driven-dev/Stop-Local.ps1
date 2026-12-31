$ErrorActionPreference = 'Stop'
$statePath = Join-Path $PSScriptRoot '.local\server.json'
if (!(Test-Path -LiteralPath $statePath)) { Write-Output '没有本项目的服务记录。'; exit 0 }
$state = Get-Content -LiteralPath $statePath -Encoding UTF8 -Raw | ConvertFrom-Json
$process = Get-Process -Id $state.pid -ErrorAction SilentlyContinue
if ($process) {
    $details = Get-CimInstance Win32_Process -Filter "ProcessId=$($state.pid)"
    if ($process.StartTime.ToUniversalTime().Ticks -ne ([datetime]$state.started).ToUniversalTime().Ticks -or $details.ExecutablePath -ne $state.python -or !$details.CommandLine.Contains($state.runner)) {
        throw '进程归属不匹配，未停止任何进程。'
    }
    # Windows venv Python can launch a second interpreter. Verify it before stopping.
    $children = @(Get-CimInstance Win32_Process -Filter "ParentProcessId=$($state.pid)" | Where-Object { $_.CommandLine -and $_.CommandLine.Contains($state.runner) -and $_.CreationDate -ge $details.CreationDate })
    foreach ($child in $children) {
        Stop-Process -Id $child.ProcessId
        Wait-Process -Id $child.ProcessId -Timeout 10 -ErrorAction SilentlyContinue
        if (Get-Process -Id $child.ProcessId -ErrorAction SilentlyContinue) { throw '子进程仍未退出。' }
    }
    if (Get-Process -Id $state.pid -ErrorAction SilentlyContinue) { Stop-Process -Id $state.pid }
    Wait-Process -Id $state.pid -Timeout 10 -ErrorAction SilentlyContinue
    # An exited process can linger in the list while a handle is open (seen on Windows PowerShell 5.1), so check HasExited and retry briefly.
    for ($i = 0; $i -lt 20; $i++) {
        $left = Get-Process -Id $state.pid -ErrorAction SilentlyContinue
        if (!$left -or $left.HasExited) { break }
        Start-Sleep -Milliseconds 250
    }
    if ($left -and !$left.HasExited) { throw '进程仍未退出。' }
}
Remove-Item -LiteralPath $statePath
Write-Output '本项目服务已停止。'
