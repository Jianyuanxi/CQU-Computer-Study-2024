# 大作业全程录屏：全屏 10 帧/秒、显示鼠标，每 30 分钟切一个 .ts 文件（中途崩了也只丢最后几秒）。
# 用法：pwsh -File 开始录屏.ps1      结束：回到这个窗口按 q
$Ffmpeg = "$env:LOCALAPPDATA\Microsoft\WinGet\Links\ffmpeg.exe"
$Out = Join-Path $PSScriptRoot '录像'
New-Item -ItemType Directory -Force $Out | Out-Null
$Stamp = Get-Date -Format 'MMdd_HHmm'
Write-Host "录屏已开始，文件存到 $Out" -ForegroundColor Green
Write-Host "把本窗口最小化即可；全部做完后回到这里按 q 结束（不要直接关窗口）。" -ForegroundColor Yellow
& $Ffmpeg -hide_banner -loglevel error -stats -f gdigrab -framerate 10 -draw_mouse 1 -i desktop `
    -vf scale=1920:1200 -c:v libx264 -preset ultrafast -crf 26 -pix_fmt yuv420p `
    -f segment -segment_time 1800 -segment_format mpegts -reset_timestamps 1 `
    "$Out\rec_${Stamp}_%02d.ts"
Write-Host "录屏已结束。" -ForegroundColor Green
