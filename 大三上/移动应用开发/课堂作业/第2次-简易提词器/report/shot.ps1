param([string]$name)
$h = "E:\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe"
$dir = "E:\ticiqi\report\shots"
New-Item -ItemType Directory -Force $dir | Out-Null
& $h shell snapshot_display -f /data/local/tmp/shot.jpeg | Out-Null
& $h file recv /data/local/tmp/shot.jpeg "$dir\tmp.jpeg" | Out-Null
python -c "from PIL import Image;Image.open(r'$dir\tmp.jpeg').save(r'$dir\$name.png')"
Remove-Item "$dir\tmp.jpeg"
Write-Output "$dir\$name.png"
