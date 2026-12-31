$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
$runtime = Join-Path $PSScriptRoot '.local'
New-Item -ItemType Directory -Path $runtime -Force | Out-Null
foreach ($port in @(5000,5173)) {
    $tcp = [System.Net.Sockets.TcpClient]::new()
    try { $tcp.Connect('127.0.0.1',$port); throw "Port $port is already in use. Open http://127.0.0.1:5173 if this project is running." }
    catch [System.Net.Sockets.SocketException] { }
    finally { $tcp.Dispose() }
}
# Portable runtime (USB copy): ..\runtime holds its own Python, packages and Node, so no install is needed on the host PC.
$portable = Join-Path (Split-Path $PSScriptRoot -Parent) 'runtime'
$python = Join-Path $PSScriptRoot 'backend\.venv\Scripts\python.exe'
$node = Join-Path $portable 'node\node.exe'
if (Test-Path -LiteralPath (Join-Path $portable 'python\python.exe')) {
    $python = Join-Path $portable 'python\python.exe'
    $env:PYTHONPATH = Join-Path $portable 'libs-oc'
}
if (!(Test-Path -LiteralPath $node)) { $node = (Get-Command node.exe).Source }
$backend = Start-Process -FilePath $python -ArgumentList 'run.py' -WorkingDirectory (Join-Path $PSScriptRoot 'backend') -WindowStyle Hidden -RedirectStandardOutput "$runtime\backend.out.log" -RedirectStandardError "$runtime\backend.err.log" -PassThru
$frontend = Start-Process -FilePath $node -ArgumentList 'node_modules/vite/bin/vite.js --host 127.0.0.1 --strictPort' -WorkingDirectory (Join-Path $PSScriptRoot 'frontend') -WindowStyle Hidden -RedirectStandardOutput "$runtime\frontend.out.log" -RedirectStandardError "$runtime\frontend.err.log" -PassThru
@{ backend = $backend.Id; frontend = $frontend.Id } | ConvertTo-Json | Set-Content -LiteralPath "$runtime\processes.json" -Encoding UTF8
Write-Host 'Started: http://127.0.0.1:5173'
