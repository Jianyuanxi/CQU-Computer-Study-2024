#!/bin/bash
# 编译并运行 StudentHBase，然后在 HBase Shell 和 HDFS 中核对结果
# 用法：bash run.sh
set -e
cd "$(dirname "$0")"
source /etc/profile.d/hbase.sh
CP="$(hbase classpath)"
mkdir -p classes
javac -encoding UTF-8 -cp "$CP" -d classes StudentHBase.java
# 屏蔽 log4j 的 INFO 日志，只保留程序输出
java -Dfile.encoding=UTF-8 -Dlog4j2.level=WARN -cp "classes:$CP" StudentHBase 2>/dev/null > api-output.txt
cat api-output.txt

echo "== HBase Shell 核对"
hbase shell -n <<'EOF' 2>/dev/null > shell-output.txt
describe 'school:student_api'
scan 'school:student_api', {COLUMNS => ['info:name', 'score:bigdata']}
get 'school:student_api', '20241001', {COLUMN => 'info:age', VERSIONS => 3}
count 'school:student_api'
EOF
cat shell-output.txt

echo "== 刷写到 HDFS 后查看表目录"
echo "flush 'school:student_api'" | hbase shell -n >/dev/null 2>&1
hdfs dfs -ls -R /hbase/data/school/student_api | grep -v '\.tmp\|recovered' > hdfs-output.txt
cat hdfs-output.txt
