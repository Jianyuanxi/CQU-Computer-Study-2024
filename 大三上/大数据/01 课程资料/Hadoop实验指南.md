# Hadoop 伪分布式环境搭建与作业提交实验指南

> **实验日期**：2026 年 10 月 17 日
> **实验环境**：Windows 11 + Docker Desktop + Hadoop 3.3.6 伪分布式模式

---

## 一、实验目的

1. 在 Docker 容器中搭建 Hadoop 3.3.6 伪分布式运行环境
2. 启动 HDFS 和 YARN 服务并通过 Web UI 监控
3. 掌握 MapReduce 作业的两种提交方式：内置 Jar 和 Hadoop Streaming（Python）
4. 学习 HDFS 文件系统基本操作和作业管理命令
5. 部署基于 Flask 的 Web 管理界面，实现通过浏览器提交和管理作业

---

## 二、实验环境

| 项目 | 版本/配置 |
|------|-----------|
| 宿计操作系统 | Windows 11 Home China |
| Docker | Docker Desktop 29.8.2 |
| Docker Compose | v5.6.0 |
| 基础镜像 | Ubuntu 22.04 |
| Java | OpenJDK 8 |
| Hadoop | 3.3.6（伪分布式模式） |
| CPU/内存 | 24 核 / 31 GB |
| HDFS 空间 | ~1007 GB |
| YARN 资源 | 4096 MB 内存 / 2 vCores |

---

## 三、实验步骤

### 3.1 创建项目目录结构

在 `C:\本科毕业设计\hadoop-docker\` 下创建以下目录结构：

```
hadoop-docker/
├── hadoop.ps1          ← 一键管理脚本（PowerShell）
├── docker-compose.yml  ← Docker Compose 编排文件
├── Dockerfile          ← 镜像构建文件
├── config/             ← Hadoop 配置文件目录
│   ├── core-site.xml
│   ├── hdfs-site.xml
│   ├── mapred-site.xml
│   ├── yarn-site.xml
│   └── hadoop-env.sh
├── scripts/            ← 启动脚本目录
│   └── entrypoint.sh
└── shared/             ← 主机↔容器文件共享目录
    ├── mapper.py
    └── reducer.py
```

**操作命令**：

```powershell
New-Item -ItemType Directory -Path "C:\本科毕业设计\hadoop-docker\config" -Force
New-Item -ItemType Directory -Path "C:\本科毕业设计\hadoop-docker\scripts" -Force
New-Item -ItemType Directory -Path "C:\本科毕业设计\hadoop-docker\shared" -Force
```

---

### 3.2 编写 Dockerfile

Dockerfile 基于 Ubuntu 22.04，安装 OpenJDK 8 和 Hadoop 3.3.6，配置 SSH 免密登录。

**关键点**：
- 使用 DaoCloud 镜像源拉取 Ubuntu（Docker Hub 在国内不可访问）
- 从清华镜像源下载 Hadoop 3.3.6 压缩包
- 设置 `HDFS_NAMENODE_USER=root` 等环境变量，解决 Hadoop 3.x 拒绝以 root 运行的问题

```dockerfile
FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

# 安装 Java 和基础工具
RUN apt-get update && apt-get install -y \
    openjdk-8-jdk \
    openssh-server \
    openssh-client \
    rsync \
    curl \
    wget \
    vim \
    net-tools \
    procps \
    && rm -rf /var/lib/apt/lists/*

ENV JAVA_HOME=/usr/lib/jvm/java-8-openjdk-amd64

# Hadoop 环境变量
ENV HADOOP_VERSION=3.3.6
ENV HADOOP_HOME=/opt/hadoop
ENV HADOOP_INSTALL=/opt/hadoop
ENV HADOOP_MAPRED_HOME=/opt/hadoop
ENV HADOOP_COMMON_HOME=/opt/hadoop
ENV HADOOP_HDFS_HOME=/opt/hadoop
ENV HADOOP_YARN_HOME=/opt/hadoop
ENV HADOOP_CONF_DIR=/opt/hadoop/etc/hadoop
ENV YARN_CONF_DIR=/opt/hadoop/etc/hadoop
ENV PATH=$PATH:/opt/hadoop/bin:/opt/hadoop/sbin

# 以 root 用户运行 Hadoop 守护进程
ENV HDFS_NAMENODE_USER=root
ENV HDFS_DATANODE_USER=root
ENV HDFS_SECONDARYNAMENODE_USER=root
ENV YARN_RESOURCEMANAGER_USER=root
ENV YARN_NODEMANAGER_USER=root

# 从清华镜像源下载并安装 Hadoop
RUN wget -q https://mirrors.tuna.tsinghua.edu.cn/apache/hadoop/common/hadoop-${HADOOP_VERSION}/hadoop-${HADOOP_VERSION}.tar.gz -O /tmp/hadoop.tar.gz \
    && tar -xzf /tmp/hadoop.tar.gz -C /opt/ \
    && mv /opt/hadoop-${HADOOP_VERSION} /opt/hadoop \
    && rm -f /tmp/hadoop.tar.gz

# 复制 Hadoop 配置文件
COPY config/core-site.xml      /opt/hadoop/etc/hadoop/core-site.xml
COPY config/hdfs-site.xml      /opt/hadoop/etc/hadoop/hdfs-site.xml
COPY config/mapred-site.xml    /opt/hadoop/etc/hadoop/mapred-site.xml
COPY config/yarn-site.xml      /opt/hadoop/etc/hadoop/yarn-site.xml
COPY config/hadoop-env.sh      /opt/hadoop/etc/hadoop/hadoop-env.sh

# 创建数据目录
RUN mkdir -p /opt/hadoop/tmp \
    && mkdir -p /opt/hadoop/hdfs/namenode \
    && mkdir -p /opt/hadoop/hdfs/datanode

# 配置 SSH 免密登录
RUN ssh-keygen -t rsa -f /root/.ssh/id_rsa -P '' \
    && cat /root/.ssh/id_rsa.pub >> /root/.ssh/authorized_keys \
    && chmod 0600 /root/.ssh/authorized_keys \
    && echo "PermitRootLogin yes" >> /etc/ssh/sshd_config

# 入口脚本
COPY scripts/entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

EXPOSE 9000 9870 8088 8042 10020 19888

ENTRYPOINT ["/entrypoint.sh"]
```

---

### 3.3 编写 docker-compose.yml

```yaml
services:
  hadoop:
    build: .
    image: hadoop-pseudo:3.3.6
    container_name: hadoop
    hostname: hadoop
    ports:
      - "9870:9870"    # HDFS NameNode Web UI
      - "8088:8088"    # YARN ResourceManager Web UI
      - "9000:9000"    # HDFS RPC
      - "8042:8042"    # NodeManager Web UI
      - "10020:10020"  # JobHistory Server
      - "19888:19888"  # JobHistory Web UI
    volumes:
      - hadoop_namenode:/opt/hadoop/hdfs/namenode
      - hadoop_datanode:/opt/hadoop/hdfs/datanode
      - ./shared:/shared
    environment:
      - HADOOP_CONF_DIR=/opt/hadoop/etc/hadoop
    stdin_open: true
    tty: true
    restart: unless-stopped

volumes:
  hadoop_namenode:
  hadoop_datanode:
```

**说明**：
- `hadoop_namenode` 和 `hadoop_datanode` 为 Docker 数据卷，持久化 HDFS 数据
- `./shared:/shared` 将主机 `shared/` 目录挂载到容器，方便文件交换
- 端口映射将容器内 Hadoop Web UI 端口暴露到主机

---

### 3.4 编写 Hadoop 配置文件

#### 3.4.1 core-site.xml

```xml
<?xml version="1.0" encoding="UTF-8"?>
<?xml-stylesheet type="text/xsl" href="configuration.xsl"?>
<configuration>
  <property>
    <name>fs.defaultFS</name>
    <value>hdfs://localhost:9000</value>
  </property>
  <property>
    <name>hadoop.tmp.dir</name>
    <value>/opt/hadoop/tmp</value>
  </property>
</configuration>
```

#### 3.4.2 hdfs-site.xml

```xml
<?xml version="1.0" encoding="UTF-8"?>
<?xml-stylesheet type="text/xsl" href="configuration.xsl"?>
<configuration>
  <property>
    <name>dfs.replication</name>
    <value>1</value>
  </property>
  <property>
    <name>dfs.namenode.name.dir</name>
    <value>file:///opt/hadoop/hdfs/namenode</value>
  </property>
  <property>
    <name>dfs.datanode.data.dir</name>
    <value>file:///opt/hadoop/hdfs/datanode</value>
  </property>
  <property>
    <name>dfs.permissions</name>
    <value>false</value>
  </property>
</configuration>
```

#### 3.4.3 mapred-site.xml

```xml
<?xml version="1.0" encoding="UTF-8"?>
<?xml-stylesheet type="text/xsl" href="configuration.xsl"?>
<configuration>
  <property>
    <name>mapreduce.framework.name</name>
    <value>yarn</value>
  </property>
  <property>
    <name>mapreduce.application.classpath</name>
    <value>$HADOOP_MAPRED_HOME/share/hadoop/mapreduce/*:$HADOOP_MAPRED_HOME/share/hadoop/mapreduce/lib/*</value>
  </property>
  <property>
    <name>mapreduce.jobhistory.address</name>
    <value>0.0.0.0:10020</value>
  </property>
  <property>
    <name>mapreduce.jobhistory.webapp.address</name>
    <value>0.0.0.0:19888</value>
  </property>
</configuration>
```

#### 3.4.4 yarn-site.xml

```xml
<?xml version="1.0" encoding="UTF-8"?>
<?xml-stylesheet type="text/xsl" href="configuration.xsl"?>
<configuration>
  <property>
    <name>yarn.nodemanager.aux-services</name>
    <value>mapreduce_shuffle</value>
  </property>
  <property>
    <name>yarn.nodemanager.env-whitelist</name>
    <value>JAVA_HOME,HADOOP_COMMON_HOME,HADOOP_HDFS_HOME,HADOOP_CONF_DIR,CLASSPATH_PREPEND_DISTCACHE,HADOOP_YARN_HOME,HADOOP_MAPRED_HOME</value>
  </property>
  <property>
    <name>yarn.resourcemanager.hostname</name>
    <value>0.0.0.0</value>
  </property>
  <property>
    <name>yarn.resourcemanager.webapp.address</name>
    <value>0.0.0.0:8088</value>
  </property>
  <property>
    <name>yarn.nodemanager.webapp.address</name>
    <value>0.0.0.0:8042</value>
  </property>
  <property>
    <name>yarn.nodemanager.resource.memory-mb</name>
    <value>4096</value>
  </property>
  <property>
    <name>yarn.nodemanager.resource.cpu-vcores</name>
    <value>2</value>
  </property>
</configuration>
```

> **重要**：`yarn.resourcemanager.hostname` 和各 `webapp.address` 必须设置为 `0.0.0.0`，否则 Web UI 将绑定到 `127.0.0.1`，无法从容器外部（主机浏览器）访问。

#### 3.4.5 hadoop-env.sh

```bash
export JAVA_HOME=/usr/lib/jvm/java-8-openjdk-amd64
export HADOOP_HOME=/opt/hadoop
export HADOOP_CONF_DIR=/opt/hadoop/etc/hadoop
export HADOOP_LOG_DIR=/opt/hadoop/logs
export HADOOP_PID_DIR=/opt/hadoop/pids
mkdir -p $HADOOP_LOG_DIR $HADOOP_PID_DIR
```

---

### 3.5 编写启动脚本 entrypoint.sh

```bash
#!/bin/bash
set -e

export JAVA_HOME=/usr/lib/jvm/java-8-openjdk-amd64
export HADOOP_HOME=/opt/hadoop
export HADOOP_CONF_DIR=/opt/hadoop/etc/hadoop
export PATH=$PATH:$HADOOP_HOME/bin:$HADOOP_HOME/sbin

mkdir -p /opt/hadoop/logs /opt/hadoop/pids /opt/hadoop/tmp

service ssh start

echo "============================================"
echo "  Hadoop 3.3.6 Pseudo-Distributed Mode"
echo "============================================"

# 首次启动格式化 NameNode
if [ ! -d "/opt/hadoop/hdfs/namenode/current" ]; then
  echo "[1/5] Formatting NameNode (first run only)..."
  $HADOOP_HOME/bin/hdfs namenode -format -force -nonInteractive
else
  echo "[1/5] NameNode already formatted, skipping..."
fi

# 启动 HDFS
echo "[2/5] Starting HDFS (NameNode + DataNode)..."
$HADOOP_HOME/sbin/start-dfs.sh

# 启动 YARN
echo "[3/5] Starting YARN (ResourceManager + NodeManager)..."
$HADOOP_HOME/sbin/start-yarn.sh

# 启动 JobHistory Server
echo "[4/5] Starting MapReduce JobHistory Server..."
$HADOOP_HOME/bin/mapred --daemon start historyserver

# 创建 HDFS 默认目录
echo "[5/5] Creating HDFS directories (if not exist)..."
$HADOOP_HOME/bin/hdfs dfs -mkdir -p /user/root /tmp /wordcount /input /output 2>/dev/null || true

echo ""
echo "============================================"
echo "  Hadoop Services Started!"
echo "============================================"
echo "Web UIs:"
echo "  HDFS NameNode:        http://localhost:9870"
echo "  YARN ResourceManager:  http://localhost:8088"
echo "  MapReduce JobHistory:  http://localhost:19888"
echo ""
jps
echo "============================================"

exec tail -f /opt/hadoop/logs/*.log 2>/dev/null || sleep infinity
```

---

### 3.6 构建镜像与启动容器

#### 3.6.1 拉取基础镜像

由于 Docker Hub 在国内无法直接访问，使用 DaoCloud 镜像源：

```powershell
# 从 DaoCloud 拉取 Ubuntu 22.04
docker pull docker.m.daocloud.io/library/ubuntu:22.04

# 标记为标准名称
docker tag docker.m.daocloud.io/library/ubuntu:22.04 ubuntu:22.04
```

#### 3.6.2 构建 Hadoop 镜像

```powershell
cd C:\本科毕业设计\hadoop-docker
docker compose build
```

构建过程包含以下步骤：
1. 加载 Ubuntu 22.04 基础镜像
2. 安装 OpenJDK 8 和基础工具（SSH、wget、vim 等）
3. 从清华源下载 Hadoop 3.3.6 压缩包（约 700 MB）
4. 复制 Hadoop 配置文件
5. 创建数据目录
6. 配置 SSH 免密登录

#### 3.6.3 启动容器

```powershell
docker compose up -d
```

#### 3.6.4 验证服务状态

```bash
# 进入容器
docker exec -it hadoop bash

# 查看所有 Java 进程
jps
```

预期输出：

```
174 NameNode
346 DataNode
570 SecondaryNameNode
872 ResourceManager
1162 NodeManager
1468 JobHistoryServer
```

共 6 个 Hadoop 守护进程全部启动。

---

### 3.7 验证 Web UI 可访问性

| Web UI | URL | 端口 | 说明 |
|--------|-----|------|------|
| HDFS NameNode | http://localhost:9870 | 9870 | 查看 HDFS 文件系统状态 |
| YARN ResourceManager | http://localhost:8088 | 8088 | 查看作业调度和集群资源 |
| NodeManager | http://localhost:8042 | 8042 | 查看节点资源使用 |
| MapReduce JobHistory | http://localhost:19888 | 19888 | 查看已完成作业详情 |

在浏览器中打开上述 URL，应能看到对应的 Hadoop Web 管理界面。

---

### 3.8 提交作业：方式一 — 内置 WordCount 示例

#### 步骤 1：创建测试数据

```bash
docker exec -it hadoop bash

# 创建测试文件
printf 'hello world hello hadoop\nhadoop mapreduce word count\nhello mapreduce\n' > /tmp/test.txt
cat /tmp/test.txt
```

输出：

```
hello world hello hadoop
hadoop mapreduce word count
hello mapreduce
```

#### 步骤 2：上传数据到 HDFS

```bash
# 清理旧的输入输出目录（如果存在）
hdfs dfs -rm -r -f /input/wordcount /output/wordcount 2>/dev/null

# 创建 HDFS 输入目录并上传文件
hdfs dfs -mkdir -p /input/wordcount
hdfs dfs -put /tmp/test.txt /input/wordcount/

# 验证上传
hdfs dfs -ls /input/wordcount/
```

输出：

```
Found 1 items
-rw-r--r--   1 root supergroup         69 2026-10-17 02:51 /input/wordcount/test.txt
```

#### 步骤 3：提交 WordCount 作业

```bash
yarn jar /opt/hadoop/share/hadoop/mapreduce/hadoop-mapreduce-examples-3.3.6.jar \
  wordcount \
  /input/wordcount \
  /output/wordcount
```

作业执行过程中会输出 Map 和 Reduce 阶段的计数器信息。

#### 步骤 4：查看作业结果

```bash
hdfs dfs -cat /output/wordcount/part-r-00000
```

输出：

```
count	1
hadoop	2
hello	3
mapreduce	2
word	1
world	1
```

**结果验证**：

| 单词 | 出现次数 | 来源行 |
|------|----------|--------|
| hello | 3 | 第 1 行 ×2 + 第 3 行 ×1 |
| hadoop | 2 | 第 1 行 ×1 + 第 2 行 ×1 |
| mapreduce | 2 | 第 2 行 ×1 + 第 3 行 ×1 |
| world | 1 | 第 1 行 ×1 |
| word | 1 | 第 2 行 ×1 |
| count | 1 | 第 2 行 ×1 |

---

### 3.9 提交作业：方式二 — Hadoop Streaming（Python）

Hadoop Streaming 允许使用 Python、Shell 等非 Java 语言编写 MapReduce 程序，通过标准输入输出与 Hadoop 交互。

#### 步骤 1：编写 Mapper（mapper.py）

将文件放在 `C:\本科毕业设计\hadoop-docker\shared\mapper.py`（容器内路径 `/shared/mapper.py`）：

```python
#!/usr/bin/env python3
import sys
for line in sys.stdin:
    for word in line.strip().split():
        print(f"{word}\t1")
```

**Mapper 逻辑**：逐行读取标准输入，按空格分词，每个单词输出 `word\t1`。

#### 步骤 2：编写 Reducer（reducer.py）

将文件放在 `C:\本科毕业设计\hadoop-docker\shared\reducer.py`（容器内路径 `/shared/reducer.py`）：

```python
#!/usr/bin/env python3
import sys
from operator import itemgetter

word2count = {}
for line in sys.stdin:
    word, count = line.strip().split('\t', 1)
    word2count[word] = word2count.get(word, 0) + int(count)

for word, count in sorted(word2count.items(), key=itemgetter(0)):
    print(f"{word}\t{count}")
```

**Reducer 逻辑**：逐行读取 `word\tcount`，按单词累加计数，最后按字母序输出。

#### 步骤 3：提交 Streaming 作业

```bash
docker exec -it hadoop bash

# 赋予执行权限
chmod +x /shared/mapper.py /shared/reducer.py

# 清理输出目录
hdfs dfs -rm -r -f /output/streaming 2>/dev/null

# 提交作业
hadoop jar /opt/hadoop/share/hadoop/tools/lib/hadoop-streaming-3.3.6.jar \
  -files /shared/mapper.py,/shared/reducer.py \
  -mapper 'python3 mapper.py' \
  -reducer 'python3 reducer.py' \
  -input /input/wordcount \
  -output /output/streaming
```

**参数说明**：

| 参数 | 说明 |
|------|------|
| `-files` | 分发到各节点的文件（mapper 和 reducer 脚本） |
| `-mapper` | Mapper 执行命令 |
| `-reducer` | Reducer 执行命令 |
| `-input` | HDFS 输入路径 |
| `-output` | HDFS 输出路径 |

#### 步骤 4：查看作业结果

```bash
hdfs dfs -cat /output/streaming/part-00000
```

输出：

```
count	1
hadoop	2
hello	3
mapreduce	2
word	1
world	1
```

与方式一结果完全一致，验证了 Python Streaming 作业的正确性。

---

### 3.10 作业管理与结果查看

#### 查看所有作业

```bash
yarn application -list -appStates ALL
```

输出：

```
Total number of applications: 2
                Application-Id             Application-Type      State     Final-State    Progress
application_1792205219241_0002    streamjob...jar    MAPREDUCE    FINISHED    SUCCEEDED    100%
application_1792205219241_0001    word count         MAPREDUCE    FINISHED    SUCCEEDED    100%
```

两个作业均成功完成（FINISHED / SUCCEEDED）。

#### 其他常用管理命令

```bash
# 查看运行中的作业
yarn application -list

# 杀死指定作业
yarn application -kill application_1792205219241_0002

# 查看作业日志
yarn logs -applicationId application_1792205219241_0002

# 查看 HDFS 根目录
hdfs dfs -ls /

# 查看 HDFS 空间使用
hdfs dfs -df -h /

# 从 HDFS 下载文件到本地
hdfs dfs -get /output/wordcount/part-r-00000 /tmp/result.txt

# 删除 HDFS 文件
hdfs dfs -rm -r /output/wordcount
```

---

### 3.11 一键管理脚本

为方便日常使用，创建 PowerShell 管理脚本 `hadoop.ps1`：

```powershell
# 启动 Hadoop
.\hadoop-docker\hadoop.ps1 up

# 查看状态
.\hadoop-docker\hadoop.ps1 status

# 进入容器 Shell
.\hadoop-docker\hadoop.ps1 shell

# 运行 MapReduce 测试（Pi 计算）
.\hadoop-docker\hadoop.ps1 test

# 查看实时日志
.\hadoop-docker\hadoop.ps1 logs

# 停止 Hadoop
.\hadoop-docker\hadoop.ps1 down

# 重启 Hadoop
.\hadoop-docker\hadoop.ps1 restart
```

---

### 3.12 部署 Hadoop Web UI（通过浏览器提交作业）

#### 背景说明

Hadoop 原生 Web UI（NameNode 9870、ResourceManager 8088 等）仅用于**监控**，不支持通过浏览器直接提交作业。提交作业必须通过命令行（`yarn jar`）或 REST API。

为实现通过 Web 浏览器提交作业，本实验在 Hadoop 容器内部署了一个基于 **Flask** 的轻量级 Web 管理界面，功能类似 Apache Hue 的核心能力。

#### 技术方案

| 项目 | 说明 |
|------|------|
| Web 框架 | Flask 3.1.3（Python 3.10） |
| 部署方式 | 容器内直接安装，无需额外镜像 |
| 端口 | 8090 |
| 代码位置 | `shared/hue-web/app.py`（共享卷，支持热更新） |
| 启动方式 | entrypoint.sh 自动安装 Flask 并后台启动 |

#### 步骤 1：创建 Flask 应用

在 `C:\本科毕业设计\hadoop-docker\shared\hue-web\` 下创建 `app.py`（约 450 行单文件应用），包含以下功能模块：

| 路由 | 功能 |
|------|------|
| `/` | 集群概览：服务状态、HDFS 空间、作业统计 |
| `/hdfs` | HDFS 文件浏览器：浏览/上传/下载/删除/查看文件 |
| `/submit` | 作业提交：三种方式（内置示例/Streaming/自定义JAR） |
| `/jobs` | 作业管理：查看列表/状态/日志/杀死作业 |

**核心设计**：
- 通过 `subprocess` 调用 Hadoop 命令（`hdfs dfs`、`yarn jar` 等）
- 前端使用内联 CSS（无需 CDN，容器内离线可用）
- 所有 Web 接口绑定 `0.0.0.0`，确保从主机可访问

**应用架构**：

```python
#!/usr/bin/env python3
from flask import Flask, request, redirect, url_for, send_file
import subprocess, os, tempfile

app = Flask(__name__)

HADOOP_HOME = "/opt/hadoop"
EXAMPLES_JAR = f"{HADOOP_HOME}/share/hadoop/mapreduce/hadoop-mapreduce-examples-3.3.6.jar"
STREAMING_JAR = f"{HADOOP_HOME}/share/hadoop/tools/lib/hadoop-streaming-3.3.6.jar"

def run_cmd(cmd, timeout=30):
    """执行 Shell 命令并返回输出"""
    r = subprocess.run(cmd, shell=True, capture_output=True, text=True, timeout=timeout)
    return r.stdout.strip() if r.returncode == 0 else f"ERROR: {r.stderr.strip()}"

# 路由: 集群概览、HDFS浏览、作业提交、作业管理
# (完整代码见 shared/hue-web/app.py)

if __name__ == "__main__":
    app.run(host="0.0.0.0", port=8090, debug=False)
```

#### 步骤 2：更新 docker-compose.yml 添加端口映射

在 `docker-compose.yml` 的 `ports` 部分添加 8090 端口：

```yaml
    ports:
      - "9870:9870"
      - "8088:8088"
      - "9000:9000"
      - "8042:8042"
      - "10020:10020"
      - "19888:19888"
      - "8090:8090"    # Hadoop Web UI（新增）
```

#### 步骤 3：更新 entrypoint.sh 添加自动启动

在 `entrypoint.sh` 的 Hadoop 服务启动之后、`tail -f` 之前，添加 Web UI 自动安装和启动逻辑：

```bash
echo "[6/6] Starting Web UI (port 8090)..."
# 安装 pip3 和 Flask（如果尚未安装）
if ! command -v pip3 &>/dev/null; then
  apt-get update -qq && apt-get install -y -qq python3-pip > /dev/null 2>&1
fi
if ! python3 -c "import flask" 2>/dev/null; then
  pip3 install flask -q 2>/dev/null
fi
# 后台启动 Flask 应用
nohup python3 /shared/hue-web/app.py > /opt/hadoop/logs/webui.log 2>&1 &
```

同时更新日志跟踪行，包含 Web UI 日志：

```bash
exec tail -f /opt/hadoop/logs/*.log /opt/hadoop/logs/webui.log 2>/dev/null || sleep infinity
```

#### 步骤 4：重建镜像并启动

由于修改了 `entrypoint.sh`（COPY 到镜像中），需要重建镜像：

```powershell
cd C:\本科毕业设计\hadoop-docker
docker compose down
docker compose build
docker compose up -d
```

> Docker 缓存机制使重建很快，仅重新执行 `COPY scripts/entrypoint.sh` 及后续层。

#### 步骤 5：验证 Web UI

等待容器启动完成后（约 30 秒），在浏览器中访问：

```
http://localhost:8090
```

验证各功能页面：

| 页面 | URL | 验证结果 |
|------|-----|----------|
| 集群概览 | http://localhost:8090 | ✅ HTTP 200 |
| HDFS 文件浏览 | http://localhost:8090/hdfs | ✅ HTTP 200 |
| 提交作业 | http://localhost:8090/submit | ✅ HTTP 200 |
| 作业管理 | http://localhost:8090/jobs | ✅ HTTP 200 |

#### Web UI 功能详解

**1. 集群概览（/）**

显示所有 Hadoop 守护进程的运行状态（NameNode、DataNode、ResourceManager 等），HDFS 空间使用情况，以及运行中/已完成作业数量统计。

**2. HDFS 文件浏览器（/hdfs）**

- 递归浏览 HDFS 目录结构
- 查看文件内容（文本文件）
- 上传本地文件到 HDFS
- 下载 HDFS 文件到本地
- 创建新目录
- 删除文件或目录（带确认提示）

**3. 作业提交（/submit）**

支持三种提交方式：

| 方式 | 说明 | 参数 |
|------|------|------|
| 内置示例 | 选择 WordCount/Pi/TeraSort 等 | HDFS 输入/输出路径 |
| Hadoop Streaming | Python mapper/reducer | 脚本路径 + HDFS 路径 |
| 自定义 JAR | 上传 JAR 文件 | 主类 + 参数 |

提交后自动跳转到作业管理页面查看状态。

**4. 作业管理（/jobs）**

- 列出所有作业（含 Application ID、名称、类型、状态、进度）
- 查看作业日志（`yarn logs`）
- 杀死运行中作业（`yarn application -kill`）
- 作业状态用颜色标签区分（绿色=完成、蓝色=运行、红色=失败、黄色=已杀死）

---

## 四、常见问题与解决方案

### 问题 1：Docker Hub 无法拉取镜像

**现象**：

```
ERROR: failed to do request: Head "https://registry-1.docker.io/v2/library/ubuntu/manifests/22.04": 
dialing registry-1.docker.io:443: connectex: A connection attempt failed...
```

**原因**：国内网络无法直接访问 Docker Hub。

**解决方案**：使用 DaoCloud 镜像源拉取基础镜像：

```powershell
docker pull docker.m.daocloud.io/library/ubuntu:22.04
docker tag docker.m.daocloud.io/library/ubuntu:22.04 ubuntu:22.04
```

---

### 问题 2：Hadoop 拒绝以 root 用户运行

**现象**：

```
ERROR: Attempting to operate on hdfs namenode as root
```

**原因**：Hadoop 3.x 默认不允许以 root 用户运行守护进程。

**解决方案**：在 Dockerfile 中设置环境变量：

```dockerfile
ENV HDFS_NAMENODE_USER=root
ENV HDFS_DATANODE_USER=root
ENV HDFS_SECONDARYNAMENODE_USER=root
ENV YARN_RESOURCEMANAGER_USER=root
ENV YARN_NODEMANAGER_USER=root
```

---

### 问题 3：YARN Web UI（8088 端口）无法从主机访问

**现象**：浏览器访问 http://localhost:8088 连接被拒绝，但容器内 `curl localhost:8088` 正常。

**诊断**：在容器内检查端口绑定：

```bash
docker exec hadoop bash -c "netstat -tlnp | grep 8088"
```

输出：

```
tcp  0  0  127.0.0.1:8088  0.0.0.0:*  LISTEN  872/java
```

ResourceManager 绑定到 `127.0.0.1:8088`（仅容器内部可访问），而非 `0.0.0.0:8088`（外部可访问）。

**原因**：`yarn-site.xml` 中 `yarn.resourcemanager.hostname` 设置为 `localhost`，导致 Web UI 绑定到回环地址。

**解决方案**：修改 `yarn-site.xml`，将 hostname 和 webapp address 显式设置为 `0.0.0.0`：

```xml
<property>
  <name>yarn.resourcemanager.hostname</name>
  <value>0.0.0.0</value>
</property>
<property>
  <name>yarn.resourcemanager.webapp.address</name>
  <value>0.0.0.0:8088</value>
</property>
```

同时修改 `mapred-site.xml` 中的 JobHistory Web UI 地址：

```xml
<property>
  <name>mapreduce.jobhistory.webapp.address</name>
  <value>0.0.0.0:19888</value>
</property>
```

修改后重建镜像并重启容器：

```powershell
docker compose down
docker compose build
docker compose up -d
```

验证修复：

```bash
docker exec hadoop bash -c "netstat -tlnp | grep -E '8088|19888'"
```

输出（修复后）：

```
tcp  0  0  0.0.0.0:8088   0.0.0.0:*  LISTEN
tcp  0  0  0.0.0.0:19888  0.0.0.0:*  LISTEN
```

---

### 问题 4：apt-get install 找不到包

**现象**：

```
E: Unable to locate package rsync
E: Unable to locate package curl
```

**原因**：在 Dockerfile 中使用 `sed` 替换 Ubuntu 源为清华 HTTPS 镜像，但 HTTPS 源需要 `apt-transport-https` 包支持，导致 `apt-get update` 失败。

**解决方案**：移除镜像源替换，直接使用 Ubuntu 默认源（容器内可正常访问）：

```dockerfile
# 删除以下行：
# RUN sed -i 's|http://archive.ubuntu.com|https://mirrors.tuna.tsinghua.edu.cn|g' /etc/apt/sources.list
# 直接使用默认源
RUN apt-get update && apt-get install -y ...
```

---

### 问题 5：Flask 应用 f-string 语法错误

**现象**：

```
File "/shared/hue-web/app.py", line 408
    </tr>"""
            ^
SyntaxError: f-string expression part cannot include a backslash
```

**原因**：Python 3.10 及以下版本中，f-string 的表达式部分（`{...}` 内）不允许包含反斜杠（`\'`）。在生成 HTML 时，`onclick="return confirm(\'删除?\')"` 中的 `\'` 触发了此限制。

**解决方案**：将含有反斜杠的字符串从 f-string 表达式中移出，改用字符串拼接：

```python
# 错误写法（f-string 中含反斜杠）
actions += f'<a onclick="return confirm(\'删除 {name}?\')">删除</a>'

# 正确写法（字符串拼接，避免 f-string 中的反斜杠）
confirm_msg = "删除此作业?"
kill_btn = '<a onclick="return confirm(\'' + confirm_msg + '\')">杀死</a>'
```

修改后使用 `python3 -m py_compile app.py` 验证语法正确。

---

## 五、实验结果汇总

### 5.1 服务启动状态

| 服务 | 进程名 | 状态 | Web UI |
|------|--------|------|--------|
| HDFS NameNode | NameNode | ✅ 运行 | http://localhost:9870 |
| HDFS DataNode | DataNode | ✅ 运行 | — |
| HDFS SecondaryNameNode | SecondaryNameNode | ✅ 运行 | — |
| YARN ResourceManager | ResourceManager | ✅ 运行 | http://localhost:8088 |
| YARN NodeManager | NodeManager | ✅ 运行 | http://localhost:8042 |
| MapReduce JobHistory | JobHistoryServer | ✅ 运行 | http://localhost:19888 |
| **Hadoop Web UI** | **Flask (Python)** | **✅ 运行** | **http://localhost:8090** |

### 5.2 作业执行结果

| 作业编号 | 作业名称 | 提交方式 | 输入 | 输出 | 状态 |
|----------|----------|----------|------|------|------|
| 1 | word count | 内置 Jar | `/input/wordcount` | `/output/wordcount` | ✅ SUCCEEDED |
| 2 | streamjob | Python Streaming | `/input/wordcount` | `/output/streaming` | ✅ SUCCEEDED |

### 5.3 WordCount 结果

```
count	1
hadoop	2
hello	3
mapreduce	2
word	1
world	1
```

### 5.4 HDFS 空间

```
Filesystem             Size     Used  Available  Use%
hdfs://localhost:9000  1006.9G  24K   947.2G    0%
```

---

## 六、附录

### 附录 A：完整文件清单

| 文件路径 | 说明 |
|----------|------|
| `hadoop-docker/Dockerfile` | Docker 镜像构建文件 |
| `hadoop-docker/docker-compose.yml` | Docker Compose 编排配置 |
| `hadoop-docker/hadoop.ps1` | PowerShell 一键管理脚本 |
| `hadoop-docker/config/core-site.xml` | Hadoop 核心配置 |
| `hadoop-docker/config/hdfs-site.xml` | HDFS 配置 |
| `hadoop-docker/config/mapred-site.xml` | MapReduce 配置 |
| `hadoop-docker/config/yarn-site.xml` | YARN 配置 |
| `hadoop-docker/config/hadoop-env.sh` | Hadoop 环境变量 |
| `hadoop-docker/scripts/entrypoint.sh` | 容器启动脚本 |
| `hadoop-docker/shared/mapper.py` | Python Mapper 脚本 |
| `hadoop-docker/shared/reducer.py` | Python Reducer 脚本 |
| `hadoop-docker/shared/hue-web/app.py` | Flask Web 管理应用（HDFS浏览+作业提交+作业管理） |

### 附录 B：Hadoop 常用命令速查

```bash
# ========== HDFS 文件操作 ==========
hdfs dfs -ls /                    # 列出根目录
hdfs dfs -ls -R /                 # 递归列出
hdfs dfs -mkdir -p /path/dir      # 创建目录
hdfs dfs -put localfile /hdfs/    # 上传文件
hdfs dfs -get /hdfs/file local    # 下载文件
hdfs dfs -cat /hdfs/file          # 查看文件内容
hdfs dfs -tail /hdfs/file         # 查看文件末尾
hdfs dfs -rm /hdfs/file           # 删除文件
hdfs dfs -rm -r /hdfs/dir         # 递归删除目录
hdfs dfs -mv /src /dst            # 移动/重命名
hdfs dfs -cp /src /dst            # 复制
hdfs dfs -chmod 755 /hdfs/file    # 修改权限
hdfs dfs -chown user:group /path  # 修改属主
hdfs dfs -df -h /                 # 查看空间使用
hdfs dfs -du -h /                 # 查看目录大小
hdfs dfs -count /path             # 统计文件数和大小
hdfs dfs -text /hdfs/file         # 查看压缩文件文本

# ========== YARN 作业管理 ==========
yarn application -list            # 查看运行中作业
yarn application -list -appStates ALL  # 查看所有作业
yarn application -kill <app_id>   # 杀死作业
yarn application -status <app_id> # 查看作业状态
yarn logs -applicationId <app_id> # 查看作业日志
yarn node -list                   # 查看节点列表
yarn queue -status                # 查看队列状态

# ========== MapReduce 作业提交 ==========
# 内置示例
yarn jar $HADOOP_HOME/share/hadoop/mapreduce/hadoop-mapreduce-examples-*.jar wordcount /input /output
yarn jar $HADOOP_HOME/share/hadoop/mapreduce/hadoop-mapreduce-examples-*.jar pi 2 5

# Hadoop Streaming（Python）
hadoop jar $HADOOP_HOME/share/hadoop/tools/lib/hadoop-streaming-*.jar \
  -files mapper.py,reducer.py \
  -mapper 'python3 mapper.py' \
  -reducer 'python3 reducer.py' \
  -input /input \
  -output /output

# 自定义 Jar
yarn jar myjob.jar MainClass /input /output

# ========== 服务管理 ==========
start-dfs.sh                      # 启动 HDFS
stop-dfs.sh                       # 停止 HDFS
start-yarn.sh                     # 启动 YARN
stop-yarn.sh                      # 停止 YARN
start-all.sh                      # 启动所有服务
stop-all.sh                       # 停止所有服务
mapred --daemon start historyserver  # 启动 JobHistory
mapred --daemon stop historyserver   # 停止 JobHistory
jps                               # 查看所有 Java 进程
```

### 附录 C：Docker 管理命令

```powershell
# 启动/停止/重启
docker compose up -d              # 启动
docker compose down              # 停止并删除容器
docker compose restart           # 重启
docker compose stop              # 停止（保留容器）

# 查看状态
docker ps                        # 运行中容器
docker logs hadoop               # 查看日志
docker logs -f hadoop            # 实时日志

# 进入容器
docker exec -it hadoop bash      # 交互式 Shell
docker exec hadoop <command>     # 执行单条命令

# 镜像管理
docker images                    # 查看本地镜像
docker compose build             # 重新构建
docker compose build --no-cache  # 无缓存构建

# 数据卷
docker volume ls                 # 查看数据卷
docker volume rm <volume>        # 删除数据卷
```

---

## 七、实验总结

本实验在 Docker 容器中成功搭建了 Hadoop 3.3.6 伪分布式环境，并完成了以下内容：

1. **环境搭建**：使用 Dockerfile + docker-compose.yml 一键构建和启动 Hadoop 环境，包含 HDFS、YARN 和 MapReduce 全部 6 个守护进程。

2. **问题排查与修复**：
   - 解决了 Docker Hub 镜像拉取问题（改用 DaoCloud 源）
   - 解决了 Hadoop 3.x root 用户运行限制（设置环境变量）
   - 解决了 YARN Web UI 无法外部访问问题（绑定地址改为 0.0.0.0）
   - 解决了 Flask f-string 反斜杠语法错误（改用字符串拼接）

3. **作业提交**：
   - 使用内置 WordCount 示例 Jar 提交 MapReduce 作业，成功完成词频统计
   - 使用 Hadoop Streaming 提交 Python 编写的 MapReduce 作业，结果与内置示例一致

4. **Web UI 部署**：在容器内部署基于 Flask 的轻量级 Web 管理界面（http://localhost:8090），实现：
   - 通过浏览器浏览和管理 HDFS 文件
   - 通过浏览器提交 MapReduce 作业（内置示例/Streaming/自定义JAR）
   - 通过浏览器查看作业状态、日志并管理作业生命周期

5. **作业管理**：通过 `yarn application -list` 命令和 Web UI 监控集群运行情况，两种方式互为补充。

本实验为后续在 Hadoop 上进行大规模数据处理和 MapReduce 程序开发奠定了环境基础。