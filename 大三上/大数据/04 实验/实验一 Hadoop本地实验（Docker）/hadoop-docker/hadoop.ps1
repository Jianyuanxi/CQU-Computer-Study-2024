# Hadoop 本地实验管理脚本
# 用法：.\hadoop.ps1 up|status|shell|test|logs|down|restart|reset
param([ValidateSet('up', 'status', 'shell', 'test', 'logs', 'down', 'restart', 'reset')][string]$Cmd = 'status')

$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

# 检测用 127.0.0.1 而不是 localhost：PowerShell 7 会先连 IPv6 的 ::1，端口只绑定在 IPv4 上，连接会一直挂到超时
function Wait-Ready {
    Write-Host '等待 HDFS 退出安全模式、Web UI 就绪...'
    for ($i = 0; $i -lt 60; $i++) {
        try {
            $null = Invoke-WebRequest http://127.0.0.1:8090 -UseBasicParsing -TimeoutSec 3
            Write-Host '就绪。' -ForegroundColor Green; return
        } catch { Start-Sleep 3 }
    }
    Write-Warning '3 分钟内未就绪，用 .\hadoop.ps1 logs 查看原因'
}

function Show-Status {
    docker compose ps
    Write-Host "`n--- jps ---"
    docker exec hadoop jps
    Write-Host "`n--- Web UI ---"
    foreach ($u in 'http://127.0.0.1:9870', 'http://127.0.0.1:8088', 'http://127.0.0.1:19888', 'http://127.0.0.1:8090') {
        try { $c = (Invoke-WebRequest $u -UseBasicParsing -TimeoutSec 5).StatusCode } catch { $c = '不可达' }
        '{0,-26} {1}' -f $u, $c
    }
}

switch ($Cmd) {
    'up'      { docker compose up -d --build; Wait-Ready; Show-Status }
    'status'  { Show-Status }
    'shell'   { docker exec -it hadoop bash }
    'test'    { docker exec hadoop bash /shared/jobs/run_all.sh }
    'logs'    { docker exec hadoop bash -c 'tail -n 50 /opt/hadoop/logs/*namenode*.log /opt/hadoop/logs/*resourcemanager*.log /opt/hadoop/logs/webui.log' }
    'down'    { docker compose down }                      # 停容器，HDFS 数据保留在卷里
    'restart' { docker compose restart; Wait-Ready; Show-Status }
    'reset'   { docker compose down -v; Write-Host '已删除容器和 HDFS 数据卷，下次 up 会重新格式化' }
}
