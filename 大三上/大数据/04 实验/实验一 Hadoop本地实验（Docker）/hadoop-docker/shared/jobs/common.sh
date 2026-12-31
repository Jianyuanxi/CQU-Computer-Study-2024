# 各实验脚本共用：打印命令再执行，输出直接作为实验记录
EXAMPLES_JAR=/opt/hadoop/share/hadoop/mapreduce/hadoop-mapreduce-examples-3.3.6.jar
STREAMING_JAR=/opt/hadoop/share/hadoop/tools/lib/hadoop-streaming-3.3.6.jar

# 容器刚启动时 NameNode 有约 30 秒安全模式，期间写操作全部失败，先等它退出
hdfs dfsadmin -safemode wait >/dev/null 2>&1

section() { printf '\n==================== %s ====================\n' "$*"; }
run() { printf '\n$ %s\n' "$*"; "$@"; }
