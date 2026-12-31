#!/bin/bash
# 在已运行 Hadoop 3.3.6 伪分布式的机器上安装并启动 HBase 2.5.16 伪分布式
set -e
F=/tmp/hbase-2.5.16-hadoop3-bin.tar.gz
tar -xzf $F -C /opt/
rm -rf /opt/hbase && mv /opt/hbase-2.5.16-hadoop3 /opt/hbase
cp /hw/hbase/hbase-site.xml /opt/hbase/conf/hbase-site.xml
cat >> /opt/hbase/conf/hbase-env.sh <<'EOF'
export JAVA_HOME=/usr/lib/jvm/java-8-openjdk-amd64
export HBASE_MANAGES_ZK=true
export HBASE_DISABLE_HADOOP_CLASSPATH_LOOKUP=true
EOF
mkdir -p /opt/hbase/zookeeper /opt/hbase/tmp
cat > /etc/profile.d/hbase.sh <<'EOF'
export HBASE_HOME=/opt/hbase
export PATH=$PATH:$HBASE_HOME/bin
EOF
echo "HBase 解压与配置完成：$(ls /opt/hbase)"
