#!/bin/bash
# 统计某个日志目录里 Agent 跟踪日志的事件类型和 Print 输出。用法：bash stat.sh <日志目录>
D=${1:-/opt/flink/log}
echo "== 事件统计"
grep -o '"entityName":"[a-z_A-Za-z]*"' $D/*trace-log.log | sort | uniq -c
echo "== Print 输出"
grep -v WARNING $D/*taskexecutor*.out | cut -c1-300
