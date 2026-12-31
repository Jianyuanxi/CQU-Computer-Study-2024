#!/bin/bash
# 实验 1：确认 6 个守护进程和集群资源
source /shared/jobs/common.sh

section "守护进程（jps）"
run jps

section "HDFS 集群报告"
run hdfs dfsadmin -report

section "HDFS 空间"
run hdfs dfs -df -h /

section "YARN 节点与队列"
run yarn node -list -all
run yarn queue -status default

section "Web UI 端口监听（应为 0.0.0.0）"
run bash -c "netstat -tlnp | grep -E ':(9870|8088|8042|19888|8090|9000) '"

section "Hadoop 版本"
run hadoop version
