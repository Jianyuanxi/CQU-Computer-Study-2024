$root = Split-Path $PSScriptRoot
Set-Location $root
function Fail($m) { Write-Host $m -ForegroundColor Red; Read-Host "按回车关闭"; exit 1 }
$names = "web", "flink", "mysql", "kafka" | ForEach-Object { "data-er-${_}:1.0" }
if (-not (Get-Command docker -ErrorAction SilentlyContinue)) { Fail "没有找到 Docker，先安装 Docker Desktop 并打开" }
$info = docker info --format "{{.OSType}} {{.Architecture}} {{.MemTotal}}" 2>$null
if ($LASTEXITCODE -or -not $info) { Fail "Docker 没在运行：先打开 Docker Desktop，等左下角变绿再双击一次" }
$os, $arch, $mem = ("$info").Trim() -split " "
if ($os -ne "linux") { Fail "Docker 现在是 Windows 容器模式：右键任务栏的 Docker 图标，点 Switch to Linux containers" }
if ($arch -ne "x86_64") { Fail "镜像只支持 Intel/AMD 处理器，这台电脑是 $arch" }
if ([int64]$mem -lt 3.5GB) { Write-Host "提醒：Docker 只分到 $([math]::Round([int64]$mem / 1GB, 1)) GB 内存，可能会卡，建议 4 GB 以上" -ForegroundColor Yellow }
$miss = $names | Where-Object { docker image inspect $_ 2>$null | Out-Null; $LASTEXITCODE }
if ($miss) {
  Write-Host "第一次运行，正在导入镜像，要几分钟，不用联网"
  docker load -i "$root\images.tar"
  if ($LASTEXITCODE) { Fail "导入失败：检查 images.tar 是否完整、磁盘是否还有 6 GB 空间" }
}
Write-Host "正在启动，大约 1 分钟"
docker compose up -d --wait --wait-timeout 240
if ($LASTEXITCODE) { Fail "没启动成功，原因见上面几行。提示端口被占用（port is already allocated）时，用记事本打开 .env 换个端口" }
$port = 8600
Get-Content .env -Encoding UTF8 | Where-Object { $_ -match "^WEB_PORT=(\d+)" } | ForEach-Object { $port = $Matches[1] }
Write-Host "启动好了：http://127.0.0.1:$port" -ForegroundColor Green
Start-Process "http://127.0.0.1:$port"
Start-Sleep 5
