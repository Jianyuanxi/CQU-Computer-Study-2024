param([string]$DevEcoHome = 'D:/Programs/Huawei/DevEco Studio')
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
Push-Location $projectRoot
try {
    $env:DEVECO_SDK_HOME = Join-Path $DevEcoHome 'sdk'
    $node = Join-Path $DevEcoHome 'tools/node/node.exe'
    $linter = Join-Path $DevEcoHome 'plugins/codelinter/run/index.js'
    $hvigor = Join-Path $DevEcoHome 'tools/hvigor/bin/hvigorw.js'
    New-Item -ItemType Directory -Force -Path 'deliverables/verification' | Out-Null
    & $node $linter -c code-linter.json5 -o deliverables/verification/code-linter.json -f json -e error .
    if ($LASTEXITCODE -ne 0) { throw 'CodeLinter failed.' }
    & $node $hvigor --mode module -p product=default -p module=entry@default -p buildMode=debug assembleHap --no-daemon
    if ($LASTEXITCODE -ne 0) { throw 'HAP build failed.' }
    Copy-Item -LiteralPath 'entry/build/default/outputs/default/entry-default-unsigned.hap' -Destination 'deliverables/NestedStateDemo-emulator.hap'
} finally {
    Pop-Location
}
