#!/bin/bash
# 在 flink:1.20.5-java17 容器内配置 Flink + Flink Agents 运行环境
set -e
FLINK_HOME=/opt/flink
# 1. PyFlink 作业需要 flink-python jar 在 lib 目录（官方安装文档要求）
cp -n $FLINK_HOME/opt/flink-python-1.20.5.jar $FLINK_HOME/lib/
# 2. 让 Flink 的 Python worker 使用装了 flink-agents 的虚拟环境
CONF=$FLINK_HOME/conf/config.yaml
grep -q '^python.executable' $CONF || cat >> $CONF <<'EOF'
python.executable: /opt/venv/bin/python
python.client.executable: /opt/venv/bin/python
EOF
# 3. Web UI 对容器外开放，TaskManager 给 2 个槽
sed -i 's/^\(\s*bind-address:\s*\)localhost/\10.0.0.0/' $CONF
sed -i 's/numberOfTaskSlots: 1/numberOfTaskSlots: 2/' $CONF
# 4. 准备输入：取官方示例数据的前 20 条评论
head -n 20 /opt/flink-agents/python/flink_agents/examples/quickstart/resources/product_review.txt > /opt/hw7/reviews_20.txt
$FLINK_HOME/bin/start-cluster.sh
sleep 8
jps
