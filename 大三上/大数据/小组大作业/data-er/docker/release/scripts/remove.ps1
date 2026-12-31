Set-Location (Split-Path $PSScriptRoot)
Write-Host "会删除这个系统的容器、数据、保存的 API key 和镜像。文件夹本身不动，以后还能重新启动。"
if ((Read-Host "确定就输入 y 再回车") -ne "y") { exit }
docker compose down -v
docker image rm data-er-web:1.0 data-er-flink:1.0 data-er-mysql:1.0 data-er-kafka:1.0
Read-Host "完成，按回车关闭"
