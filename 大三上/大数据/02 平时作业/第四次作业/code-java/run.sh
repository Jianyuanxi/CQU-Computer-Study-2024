#!/bin/bash
# 编译 Java 版矩阵乘法并在 Hadoop 伪分布式集群上运行
# 用法：bash run.sh build | small | large | twostep
set -e
cd "$(dirname "$0")"
CASE=${1:-small}

if [ "$CASE" = build ]; then
  mkdir -p classes
  javac -encoding UTF-8 -cp "$(hadoop classpath)" -d classes *.java
  jar cf mm.jar -C classes .
  ls -l mm.jar
  exit 0
fi

if [ "$CASE" = small ]; then
  M=2; P=2; cp small.txt /tmp/matrix-small.txt; IN=small
else
  M=200; N=150; P=100; IN=large
  python3 gen_matrix.py $M $N $P 0.3 2026 > /tmp/matrix-large.txt
fi
echo "== 输入：$(wc -l < /tmp/matrix-$IN.txt) 个非零元素，C 为 ${M}x${P}"
hdfs dfs -mkdir -p /input/mmj-$IN
hdfs dfs -put -f /tmp/matrix-$IN.txt /input/mmj-$IN/

if [ "$CASE" = twostep ]; then
  hdfs dfs -rm -r -f -skipTrash /tmp/mmj-mid /output/mmj-twostep >/dev/null
  hadoop jar mm.jar MatrixMultiplyTwoStep /input/mmj-$IN /tmp/mmj-mid /output/mmj-twostep 2
  OUT=/output/mmj-twostep
else
  hdfs dfs -rm -r -f -skipTrash /output/mmj-$IN >/dev/null
  hadoop jar mm.jar MatrixMultiply /input/mmj-$IN /output/mmj-$IN $M $P 2
  OUT=/output/mmj-$IN
fi

echo "== 结果目录"
hdfs dfs -ls $OUT
hdfs dfs -cat "$OUT/part-*" | sort -t, -k1,1n -k2,2n > /tmp/mmj-$CASE.txt
echo "== 结果前 8 行"
head -n 8 /tmp/mmj-$CASE.txt
echo "== 与单机直接计算的结果比对"
python3 verify.py /tmp/matrix-$IN.txt /tmp/mmj-$CASE.txt
