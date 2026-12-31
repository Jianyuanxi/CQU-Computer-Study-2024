#!/bin/bash
# 实验 6（扩展）：自带示例 pi（蒙特卡洛估算圆周率）和 grep（正则统计）
source /shared/jobs/common.sh

section "6.1 pi：10 个 Map，每个 Map 投 10 万个点"
run yarn jar $EXAMPLES_JAR pi 10 100000

section "6.2 grep：统计课程数据中首字母大写的单词（内部是 search + sort 两个作业串联）"
run hdfs dfs -rm -r -f /output/grep
run yarn jar $EXAMPLES_JAR grep /input/myword /output/grep '[A-Z][a-z]+'
run hdfs dfs -cat /output/grep/part-r-00000
