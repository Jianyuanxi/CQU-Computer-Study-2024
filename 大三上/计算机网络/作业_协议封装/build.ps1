# Build netpdu and test_layers with gcc (MinGW/MSYS2 on Windows, or gcc on Linux/macOS via pwsh)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
New-Item -ItemType Directory -Force build | Out-Null
$flags = @('-std=c99', '-Wall', '-Wextra', '-O2', '-Iinclude')
$lib = @('src/common.c', 'src/fileio.c', 'src/udp_encap.c', 'src/udp_decap.c',
         'src/ip_encap.c', 'src/ip_decap.c', 'src/ip_frag.c', 'src/eth_encap.c', 'src/eth_decap.c')
gcc @flags -o build/netpdu @lib src/main.c
if ($LASTEXITCODE) { exit $LASTEXITCODE }
gcc @flags -Itests -o build/test_layers @lib tests/test_layers.c
if ($LASTEXITCODE) { exit $LASTEXITCODE }
Write-Host 'OK: build/netpdu  build/test_layers'
