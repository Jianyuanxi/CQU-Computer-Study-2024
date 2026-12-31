#!/bin/bash
# 实验 9（进阶案例）：电商订单分析——三段 Java MapReduce 作业链
#   作业 1 清洗 + Join：分布式缓存做 Map 端 Join（商品表），MultipleInputs 做 Reduce 端 Join（用户表），计数器统计脏数据
#   作业 2 聚合：自定义 Writable 同时传金额和订单数，Combiner 本地预聚合
#   作业 3 Top-N：组合键 + 自定义 Partitioner + 分组比较器（二次排序），求每省销售额前 3 的品类
source /shared/jobs/common.sh
C=/shared/case-ecommerce
TOPN=${TOPN:-3}

section "9.1 生成并上传数据（500 万订单 + 20 万用户 + 3000 商品）"
if ! hdfs dfs -test -e /input/ecom/orders/orders.log; then
  run python3 $C/gen_data.py /tmp/ecom
  hdfs dfs -mkdir -p /input/ecom/orders /input/ecom/users /input/ecom/products
  run hdfs dfs -put -f /tmp/ecom/orders.log /input/ecom/orders/
  run hdfs dfs -put -f /tmp/ecom/users.csv /input/ecom/users/
  run hdfs dfs -put -f /tmp/ecom/products.csv /input/ecom/products/
  rm -rf /tmp/ecom
fi
run hdfs dfs -du -h /input/ecom
for f in orders/orders.log users/users.csv products/products.csv; do
  echo "--- $f 前 3 行"; hdfs dfs -cat /input/ecom/$f 2>/dev/null | head -3
done

section "9.2 编译 Java 源码并打包"
run bash -c "rm -rf /tmp/ecom-classes && mkdir -p /tmp/ecom-classes && javac -encoding UTF-8 -cp \$(hadoop classpath) -d /tmp/ecom-classes $C/src/ecom/*.java && jar cf /tmp/ecom.jar -C /tmp/ecom-classes . && jar tf /tmp/ecom.jar | grep class"

section "9.3 运行三段作业链"
run bash -c "hadoop jar /tmp/ecom.jar ecom.EcomDriver -D ecom.topn=$TOPN /input/ecom/orders /input/ecom/users /input/ecom/products/products.csv /output/ecom > /tmp/ecom-driver.log 2>&1"
echo "返回码: $?"
grep -E "^>>>|^COUNTER|Launched (map|reduce) tasks|Map output records|Combine (input|output) records|Reduce shuffle bytes|Reduce input groups" /tmp/ecom-driver.log | sed 's/^[[:space:]]*/    /'

section "9.4 中间结果（作业 2：省份×品类 聚合，前 5 行）"
run bash -c "hdfs dfs -cat /output/ecom/2-agg/part-* | head -5"
run bash -c "hdfs dfs -cat /output/ecom/2-agg/part-* | wc -l"

section "9.5 最终结果：每省销售额 Top-$TOPN 品类（省份 名次 品类 金额(元) 订单数）"
run bash -c "hdfs dfs -cat /output/ecom/3-topn/part-* | sort -t\$'\t' -k1,1 -k2,2n"

section "9.6 独立复算核对（单机 Python 不经 MapReduce 重新计算）"
run python3 $C/verify.py /tmp/ecom-driver.log $TOPN
