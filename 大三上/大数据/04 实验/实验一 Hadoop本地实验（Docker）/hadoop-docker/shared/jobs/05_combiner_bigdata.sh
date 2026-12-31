#!/bin/bash
# 实验 5（扩展）：300 MB 语料，观察 HDFS 分块→Map 分片，并对比有无 Combiner 的 Shuffle 数据量
source /shared/jobs/common.sh
SIZE_MB=${SIZE_MB:-300}

section "5.1 生成语料并上传（块大小 128 MB）"
if ! hdfs dfs -test -e /input/corpus/corpus.txt; then
  run python3 /shared/jobs/gen_corpus.py /tmp/corpus.txt $SIZE_MB
  run hdfs dfs -mkdir -p /input/corpus
  run hdfs dfs -put -f /tmp/corpus.txt /input/corpus/
  rm -f /tmp/corpus.txt
fi
run hdfs dfs -du -h /input/corpus
run bash -c "hdfs fsck /input/corpus/corpus.txt -files -blocks | grep -E 'blocks|Total blocks|BP-' | head -8"

# 跑 Streaming 作业并提取关键计数器，参数 1 为作业名，其余为额外参数
run_job() {
  local name=$1; shift
  hdfs dfs -rm -r -f /output/$name >/dev/null 2>&1
  local start=$(date +%s)
  hadoop jar $STREAMING_JAR \
    -D mapreduce.job.name=$name \
    -D mapreduce.job.reduces=2 \
    -files /shared/mapper.py,/shared/reducer.py \
    -mapper "python3 mapper.py" -reducer "python3 reducer.py" \
    "$@" -input /input/corpus -output /output/$name > /tmp/$name.log 2>&1
  local rc=$? end=$(date +%s)
  echo "作业 $name 返回码=$rc 耗时=$((end - start)) 秒"
  grep -E "Launched map tasks|Launched reduce tasks|Map input records|Map output records|Combine input records|Combine output records|Map output materialized bytes|Reduce shuffle bytes|Reduce input records|Reduce output records|Spilled Records" /tmp/$name.log | sed 's/^[[:space:]]*/    /'
}

section "5.2 不用 Combiner"
run_job corpus-no-combiner

section "5.3 使用 Combiner（reducer.py 兼作 combiner）"
run_job corpus-with-combiner -combiner "python3 reducer.py"

section "5.4 两次结果是否一致、高频词 Top 10"
hdfs dfs -cat /output/corpus-no-combiner/part-*   | sort > /tmp/a.txt
hdfs dfs -cat /output/corpus-with-combiner/part-* | sort > /tmp/b.txt
run bash -c "wc -l /tmp/a.txt /tmp/b.txt"
run cmp /tmp/a.txt /tmp/b.txt && echo "结论：有无 Combiner 结果完全一致"
run bash -c "sort -t\$'\t' -k2,2nr /tmp/b.txt | head -10"
