#!/bin/bash
# 在 Hadoop 伪分布式环境中运行矩阵乘法 MapReduce（Hadoop Streaming + Python）
# 用法：bash run.sh small   2x3 乘 3x2 的示例矩阵
#       bash run.sh large   200x150 乘 150x100 的随机稀疏矩阵，并与单机结果比对
set -e
cd "$(dirname "$0")"
JAR=$HADOOP_HOME/share/hadoop/tools/lib/hadoop-streaming-3.3.6.jar
CASE=${1:-small}

if [ "$CASE" = small ]; then
  M=2; P=2; cp small.txt /tmp/matrix-$CASE.txt
else
  M=200; N=150; P=100
  python3 gen_matrix.py $M $N $P 0.3 2026 > /tmp/matrix-$CASE.txt
fi
echo "== 输入：$(wc -l < /tmp/matrix-$CASE.txt) 个非零元素，C 为 ${M}x${P}"

echo "== 1. 本地管道模拟：cat | map | sort | reduce"
cat /tmp/matrix-$CASE.txt | MATRIX_M=$M MATRIX_P=$P python3 mapper.py \
  | sort | python3 reducer.py > /tmp/local-$CASE.txt
head -n 4 /tmp/local-$CASE.txt

echo "== 2. 上传到 HDFS"
hdfs dfs -mkdir -p /input/matrix-$CASE
hdfs dfs -put -f /tmp/matrix-$CASE.txt /input/matrix-$CASE/
hdfs dfs -rm -r -f -skipTrash /output/matrix-$CASE

echo "== 3. 提交 Streaming 作业"
hadoop jar $JAR \
  -D mapreduce.job.name=matrix-multiply-$CASE \
  -D mapreduce.job.reduces=2 \
  -files mapper.py,reducer.py \
  -cmdenv MATRIX_M=$M -cmdenv MATRIX_P=$P \
  -mapper "python3 mapper.py" \
  -reducer "python3 reducer.py" \
  -input /input/matrix-$CASE \
  -output /output/matrix-$CASE

echo "== 4. 查看结果"
hdfs dfs -ls /output/matrix-$CASE
hdfs dfs -cat "/output/matrix-$CASE/part-*" | sort -t, -k1,1n -k2,2n > /tmp/mr-$CASE.txt
head -n 8 /tmp/mr-$CASE.txt

echo "== 5. 与单机直接计算的结果比对"
python3 verify.py /tmp/matrix-$CASE.txt /tmp/mr-$CASE.txt
