# 编译并打包：pwsh ./build.ps1   （需要 JDK 17+）
# 产物：out/whiteboard.jar（双击或 java -jar 运行客户端；服务器见 README）
# 加 -Test 同时编译并运行协议自动测试；加 -Package 打免安装包
param([switch]$Test, [switch]$Package)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
if (Test-Path out) { Remove-Item -Recurse -Force out }
New-Item -ItemType Directory -Force out/classes | Out-Null

$src = Get-ChildItem -Recurse src -Filter *.java | ForEach-Object FullName
if ($Test) { $src += Get-ChildItem -Recurse test -Filter *.java | ForEach-Object FullName }
javac -encoding UTF-8 --release 17 -d out/classes $src
if ($LASTEXITCODE) { throw "编译失败" }

"Main-Class: wb.client.ClientMain`n" | Set-Content -NoNewline -Encoding ascii out/manifest.txt
jar --create --file out/whiteboard.jar --manifest out/manifest.txt -C out/classes wb/common -C out/classes wb/client -C out/classes wb/server
if ($LASTEXITCODE) { throw "打包失败" }
Write-Host "已生成 out/whiteboard.jar"

if ($Test) {
    java "-Dsun.stdout.encoding=UTF-8" -cp out/classes wb.test.ProtocolTest
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
}

# 加 -Package：打成双击即用的免安装包（自带精简 Java 运行时，对方电脑不用装 Java）
if ($Package) {
    New-Item -ItemType Directory -Force out/app | Out-Null
    Copy-Item out/whiteboard.jar out/app/
    jlink --add-modules java.base,java.desktop,java.prefs --strip-debug --no-header-files --no-man-pages --compress=2 --output out/runtime
    if ($LASTEXITCODE) { throw "jlink 失败" }
    jpackage --type app-image --name 共享白板 --app-version 1.0 --input out/app --main-jar whiteboard.jar `
        --main-class wb.client.ClientMain --icon packaging/app.ico --runtime-image out/runtime `
        --java-options "-Xmx256m" --dest out/pkg
    if ($LASTEXITCODE) { throw "jpackage 失败" }
    Compress-Archive -Path out/pkg/共享白板 -DestinationPath out/共享白板.zip -Force
    Write-Host "已生成 out/pkg/共享白板/共享白板.exe 和 out/共享白板.zip"
}
