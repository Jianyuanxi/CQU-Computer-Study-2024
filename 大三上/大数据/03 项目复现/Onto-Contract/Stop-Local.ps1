$ErrorActionPreference = 'Stop'
$stateFile = Join-Path $PSScriptRoot '.local\processes.json'
if (!(Test-Path -LiteralPath $stateFile)) { Write-Host 'No saved local processes.'; exit }
$state = Get-Content -LiteralPath $stateFile -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($kind in @('backend','frontend')) {
    $processId = [int]$state.$kind
    $process = Get-CimInstance Win32_Process -Filter "ProcessId = $processId" -ErrorAction SilentlyContinue
    if (!$process) { continue }
    $expected = if ($kind -eq 'backend') { 'run.py' } else { 'node_modules/vite/bin/vite.js --host 127.0.0.1 --strictPort' }
    $logFile = Join-Path $PSScriptRoot ".local\$kind.out.log"
    if ($process.CommandLine -notlike "*$expected*") { throw "PID $processId does not match the saved service; refusing to stop it." }
    $stateTime = (Get-Item -LiteralPath $stateFile).LastWriteTime
    if ($process.CreationDate -gt $stateTime) { throw "PID $processId has been reused; refusing to stop it." }
    Stop-Process -Id $processId
    Write-Host "Stopped $kind ($processId)"
}
