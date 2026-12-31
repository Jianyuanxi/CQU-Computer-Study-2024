#!/bin/bash
# 实验 4：Hadoop Streaming 提交 Python MapReduce（指南方式二），并与 jar 结果逐行对比
source /shared/jobs/common.sh

section "4.0 先在本地用管道模拟 MapReduce（cat | map | sort | reduce）"
run bash -c "cat /shared/data/test.txt | python3 /shared/mapper.py | sort | python3 /shared/reducer.py"

section "4.1 Streaming 作业：指南测试数据"
run hdfs dfs -rm -r -f /output/streaming
run hadoop jar $STREAMING_JAR \
  -D mapreduce.job.name=wordcount-streaming \
  -files /shared/mapper.py,/shared/reducer.py \
  -mapper "python3 mapper.py" \
  -reducer "python3 reducer.py" \
  -input /input/wordcount \
  -output /output/streaming
run hdfs dfs -cat /output/streaming/part-00000

section "4.2 结果一致性校验：jar 版 vs Streaming 版"
hdfs dfs -cat /output/wordcount/part-r-00000 | sort > /tmp/jar.txt
hdfs dfs -cat /output/streaming/part-*      | sort > /tmp/streaming.txt
run diff /tmp/jar.txt /tmp/streaming.txt && echo "结论：两种方式结果完全一致（diff 无输出）"

section "4.3 Streaming 自定义分隔符：统计 playerinfo.txt 中每个人名出现次数"
run hdfs dfs -rm -r -f /output/player-streaming
run hadoop jar $STREAMING_JAR \
  -D mapreduce.job.name=player-count-streaming \
  -files /shared/mapper.py,/shared/reducer.py \
  -cmdenv WC_SEP=, \
  -mapper "python3 mapper.py" \
  -reducer "python3 reducer.py" \
  -input /input/player \
  -output /output/player-streaming
run bash -c "hdfs dfs -cat /output/player-streaming/part-* | sort -t\$'\t' -k2,2nr -k1,1"
