#!/bin/bash
# 实验 3：用 Hadoop 自带示例 jar 提交 WordCount（指南方式一），再换课程包数据跑一遍
source /shared/jobs/common.sh

section "3.1 指南测试数据"
run hdfs dfs -rm -r -f /input/wordcount /output/wordcount
run hdfs dfs -mkdir -p /input/wordcount
run hdfs dfs -put /shared/data/test.txt /input/wordcount/
run hdfs dfs -cat /input/wordcount/test.txt
run yarn jar $EXAMPLES_JAR wordcount /input/wordcount /output/wordcount
run hdfs dfs -ls /output/wordcount
run hdfs dfs -cat /output/wordcount/part-r-00000

section "3.2 课程实验二数据（myword01.txt + myword02.txt）"
run hdfs dfs -rm -r -f /input/myword /output/myword
run hdfs dfs -mkdir -p /input/myword
run hdfs dfs -put /shared/data/myword01.txt /shared/data/myword02.txt /input/myword/
run yarn jar $EXAMPLES_JAR wordcount /input/myword /output/myword
run hdfs dfs -cat /output/myword/part-r-00000

section "3.3 课程实验一数据（playerinfo.txt，逗号分隔）"
run hdfs dfs -rm -r -f /input/player /output/player-jar
run hdfs dfs -mkdir -p /input/player
run hdfs dfs -put /shared/data/playerinfo.txt /input/player/
run yarn jar $EXAMPLES_JAR wordcount /input/player /output/player-jar
run hdfs dfs -cat /output/player-jar/part-r-00000
echo
echo "说明：自带 wordcount 只按空白分词，整行“Alex,James,Lax,Genu”被当成一个词，"
echo "      所以这里统计的是“相同行”出现次数，不是人名次数。实验 4 用 Streaming 自定义分隔符解决。"
