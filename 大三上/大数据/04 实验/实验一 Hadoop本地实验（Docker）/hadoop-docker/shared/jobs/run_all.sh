#!/bin/bash
# 依次运行全部实验，每个实验的完整输出存到 /shared/results/NN-名称.txt
OUT=/shared/results
mkdir -p $OUT
cd /shared/jobs
for s in 01_cluster_status.sh 02_hdfs_ops.sh 03_wordcount_jar.sh 04_streaming.sh \
         05_combiner_bigdata.sh 06_pi_and_examples.sh 07_webhdfs_api.py 08_job_mgmt.sh \
         09_ecommerce_case.sh; do
  name=${s%.*}
  echo ">>> $s"
  start=$(date +%s)
  if [[ $s == *.py ]]; then python3 $s; else bash $s; fi > $OUT/$name.txt 2>&1
  echo "    返回码=$? 耗时=$(( $(date +%s) - start ))s → $OUT/$name.txt"
done
