#!/bin/bash
# ZooKeeper 基本操作演示：持久节点、顺序节点、临时节点、读写与版本号
# 运行环境：HBase 伪分布式自带的 ZooKeeper（localhost:2181），客户端用 hbase zkcli
source /etc/profile.d/hbase.sh
zk() { echo "[zk] $*"; hbase zkcli "$@" 2>&1 | grep -vE 'SLF4J|^\s*$|^[0-9]{4}-|^(WATCHER|WatchedEvent|Connecting|JLine)'; }

zk deleteall /demo >/dev/null
zk create /demo "zookeeper demo"
zk create /demo/config "timeout=30"
zk get /demo/config
zk set /demo/config "timeout=60"
zk get -s /demo/config
zk create -s /demo/task- "job"
zk create -s /demo/task- "job"
zk create -s /demo/task- "job"
zk ls /demo
echo "[说明] 下一条在同一个会话里创建临时节点并立即列出，会话结束后再列一次"
printf 'create -e /demo/worker1 "alive"\nls /demo\nquit\n' \
  | hbase zkcli 2>&1 | grep -E '^\[|Created'
zk ls /demo
zk ls /
