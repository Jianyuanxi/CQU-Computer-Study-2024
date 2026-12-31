#!/bin/bash
# 实验 8：YARN 作业管理——列表、状态、日志、杀作业
source /shared/jobs/common.sh

section "8.1 所有作业"
run yarn application -list -appStates ALL

LAST=$(yarn application -list -appStates FINISHED 2>/dev/null | awk '/^application_/{print $1}' | sort | tail -1)
section "8.2 单个作业状态：$LAST"
run yarn application -status $LAST

section "8.3 作业日志（日志聚合后可查，截取前 40 行）"
# 作业刚结束时 NodeManager 还在上传日志，最多等 60 秒
for i in $(seq 1 20); do
  yarn logs -applicationId $LAST 2>/dev/null | grep -q "^Container:" && break
  sleep 3
done
run bash -c "yarn logs -applicationId $LAST 2>/dev/null | head -40"

section "8.4 提交一个长作业后杀掉"
yarn jar $EXAMPLES_JAR pi 4 50000000 > /tmp/long-pi.log 2>&1 &
for i in $(seq 1 30); do
  APP=$(yarn application -list -appStates RUNNING,ACCEPTED 2>/dev/null | awk '/^application_/{print $1}' | head -1)
  [ -n "$APP" ] && break
  sleep 2
done
run yarn application -list
run yarn application -kill $APP
sleep 3
run yarn application -status $APP
wait

section "8.5 MapReduce 作业历史（mapred job）"
run bash -c "mapred job -list all 2>/dev/null | head -25"
