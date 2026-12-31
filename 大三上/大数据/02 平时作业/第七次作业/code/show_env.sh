#!/bin/bash
# 输出环境核验信息，用于报告截图
echo '$ cat /etc/os-release | head -1 && java -version'
head -1 /etc/os-release
java -version 2>&1 | head -1
echo '$ /opt/flink/bin/flink --version'
/opt/flink/bin/flink --version 2>/dev/null | grep -v WARNING
echo '$ /opt/venv/bin/python -V && pip list | grep -iE "flink|pemja|ollama"'
/opt/venv/bin/python -V
/opt/venv/bin/pip list 2>/dev/null | grep -iE 'flink|pemja|ollama'
echo '$ ls /opt/flink/lib | grep python'
ls /opt/flink/lib | grep python
echo '$ grep python /opt/flink/conf/config.yaml'
grep python /opt/flink/conf/config.yaml
echo '$ curl -s http://host.docker.internal:11434/api/tags   # 只列出模型名'
curl -s http://host.docker.internal:11434/api/tags | /opt/venv/bin/python -c "import sys,json;[print(m['name']) for m in json.load(sys.stdin)['models']]"
