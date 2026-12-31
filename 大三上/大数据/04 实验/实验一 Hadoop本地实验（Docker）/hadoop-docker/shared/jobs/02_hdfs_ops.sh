#!/bin/bash
# 实验 2：HDFS 文件系统增删改查（对应课程实验一的「HDFS 增删改查操作」）
source /shared/jobs/common.sh
D=/exp/hdfs-ops
hdfs dfs -rm -r -f -skipTrash $D >/dev/null 2>&1

section "增：建目录、上传、追加"
run hdfs dfs -mkdir -p $D/input $D/backup
run hdfs dfs -put /shared/data/playerinfo.txt $D/input/
run hdfs dfs -copyFromLocal /shared/data/myword01.txt /shared/data/myword02.txt $D/input/
run bash -c "echo 'Shanghai is a big city' | hdfs dfs -appendToFile - $D/input/myword02.txt"
run hdfs dfs -touchz $D/input/empty.txt

section "查：列目录、看内容、统计"
run hdfs dfs -ls -R $D
run hdfs dfs -cat $D/input/playerinfo.txt
run hdfs dfs -tail $D/input/myword02.txt
run hdfs dfs -count $D
run hdfs dfs -du -h $D/input
run hdfs dfs -stat "名称:%n 大小:%b 副本:%r 块大小:%o 修改时间:%y" $D/input/playerinfo.txt
run hdfs dfs -test -e $D/input/empty.txt
echo "test -e 返回码: $?（0 表示存在）"

section "改：复制、移动重命名、权限、副本数"
run hdfs dfs -cp $D/input/playerinfo.txt $D/backup/
run hdfs dfs -mv $D/backup/playerinfo.txt $D/backup/playerinfo.bak
run hdfs dfs -chmod 640 $D/backup/playerinfo.bak
run hdfs dfs -setrep 1 $D/backup/playerinfo.bak
run hdfs dfs -ls $D/backup

section "下载：get 与 getmerge"
rm -rf /tmp/hdfs-ops && mkdir -p /tmp/hdfs-ops
run hdfs dfs -get $D/input/playerinfo.txt /tmp/hdfs-ops/
run hdfs dfs -getmerge $D/input/myword01.txt $D/input/myword02.txt /tmp/hdfs-ops/merged.txt
run ls -l /tmp/hdfs-ops
run cat /tmp/hdfs-ops/merged.txt

section "块与副本：fsck"
run hdfs fsck $D/input/playerinfo.txt -files -blocks -locations

section "删：文件、目录"
run hdfs dfs -rm $D/input/empty.txt
run hdfs dfs -rm -r -skipTrash $D/backup
run hdfs dfs -ls -R $D
