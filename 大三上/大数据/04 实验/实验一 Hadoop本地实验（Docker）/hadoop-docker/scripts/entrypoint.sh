#!/bin/bash
set -e

export JAVA_HOME=/usr/lib/jvm/java-8-openjdk-amd64
export HADOOP_HOME=/opt/hadoop
export HADOOP_CONF_DIR=/opt/hadoop/etc/hadoop
export PATH=$PATH:$HADOOP_HOME/bin:$HADOOP_HOME/sbin

mkdir -p /opt/hadoop/logs /opt/hadoop/pids /opt/hadoop/tmp
# 容器重启后旧的 pid 文件会让 start-dfs.sh 误以为进程还在
rm -f /opt/hadoop/pids/*.pid

service ssh start

echo "============================================"
echo "  Hadoop 3.3.6 Pseudo-Distributed Mode"
echo "============================================"

if [ ! -d "/opt/hadoop/hdfs/namenode/current" ]; then
  echo "[1/6] Formatting NameNode (first run only)..."
  hdfs namenode -format -force -nonInteractive
else
  echo "[1/6] NameNode already formatted, skipping..."
fi

echo "[2/6] Starting HDFS (NameNode + DataNode + SecondaryNameNode)..."
start-dfs.sh

echo "[3/6] Starting YARN (ResourceManager + NodeManager)..."
start-yarn.sh

echo "[4/6] Starting MapReduce JobHistory Server..."
mapred --daemon start historyserver

echo "[5/6] Creating HDFS directories..."
hdfs dfsadmin -safemode wait
hdfs dfs -mkdir -p /user/root /tmp /input /output /tmp/hadoop-yarn/staging
hdfs dfs -chmod -R 1777 /tmp

echo "[6/6] Starting Web UI (port 8090)..."
nohup python3 /shared/hue-web/app.py > /opt/hadoop/logs/webui.log 2>&1 &

echo ""
echo "Hadoop services started:"
echo "  HDFS NameNode:        http://localhost:9870"
echo "  YARN ResourceManager: http://localhost:8088"
echo "  MapReduce JobHistory: http://localhost:19888"
echo "  Web 管理界面:          http://localhost:8090"
jps
echo "============================================"

exec tail -F /opt/hadoop/logs/webui.log
