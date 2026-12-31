FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

# Java 8、SSH（start-dfs.sh 依赖）、Python3（Streaming 作业和 Web 管理界面用）
RUN apt-get update && apt-get install -y --no-install-recommends \
    openjdk-8-jdk-headless \
    openssh-server \
    openssh-client \
    rsync \
    curl \
    ca-certificates \
    vim \
    net-tools \
    procps \
    python3 \
    python3-flask \
    && rm -rf /var/lib/apt/lists/*

ENV JAVA_HOME=/usr/lib/jvm/java-8-openjdk-amd64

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

# Hadoop 3.x 默认拒绝以 root 启动守护进程
ENV HDFS_NAMENODE_USER=root
ENV HDFS_DATANODE_USER=root
ENV HDFS_SECONDARYNAMENODE_USER=root
ENV YARN_RESOURCEMANAGER_USER=root
ENV YARN_NODEMANAGER_USER=root

# 依次尝试华为云、清华镜像和 Apache 归档站，下载后用官方 SHA-512 校验
RUN set -e; \
    F=hadoop-${HADOOP_VERSION}.tar.gz; \
    for M in https://mirrors.huaweicloud.com/apache \
             https://mirrors.tuna.tsinghua.edu.cn/apache \
             https://archive.apache.org/dist; do \
      curl -fSL --retry 3 -o /tmp/$F $M/hadoop/common/hadoop-${HADOOP_VERSION}/$F && break; \
    done; \
    curl -fsSL -o /tmp/$F.sha512 https://archive.apache.org/dist/hadoop/common/hadoop-${HADOOP_VERSION}/$F.sha512; \
    EXPECT=$(grep -oE '[0-9a-fA-F]{128}' /tmp/$F.sha512 | tr 'A-F' 'a-f'); \
    ACTUAL=$(sha512sum /tmp/$F | cut -d' ' -f1); \
    [ "$EXPECT" = "$ACTUAL" ] || { echo "SHA-512 mismatch"; exit 1; }; \
    tar -xzf /tmp/$F -C /opt/; \
    mv /opt/hadoop-${HADOOP_VERSION} /opt/hadoop; \
    rm -rf /tmp/$F /tmp/$F.sha512 /opt/hadoop/share/doc

COPY config/core-site.xml   /opt/hadoop/etc/hadoop/core-site.xml
COPY config/hdfs-site.xml   /opt/hadoop/etc/hadoop/hdfs-site.xml
COPY config/mapred-site.xml /opt/hadoop/etc/hadoop/mapred-site.xml
COPY config/yarn-site.xml   /opt/hadoop/etc/hadoop/yarn-site.xml
COPY config/hadoop-env.sh   /opt/hadoop/etc/hadoop/hadoop-env.sh

RUN mkdir -p /opt/hadoop/tmp /opt/hadoop/hdfs/namenode /opt/hadoop/hdfs/datanode

# 伪分布式下 start-dfs.sh 也要通过 SSH 连本机
RUN ssh-keygen -t rsa -f /root/.ssh/id_rsa -P '' \
    && cat /root/.ssh/id_rsa.pub >> /root/.ssh/authorized_keys \
    && chmod 0600 /root/.ssh/authorized_keys \
    && printf 'Host *\n  StrictHostKeyChecking no\n  UserKnownHostsFile /dev/null\n  LogLevel ERROR\n' > /root/.ssh/config

COPY scripts/entrypoint.sh /entrypoint.sh
RUN sed -i 's/\r$//' /entrypoint.sh && chmod +x /entrypoint.sh

EXPOSE 9000 9870 9864 8088 8042 10020 19888 8090

ENTRYPOINT ["/entrypoint.sh"]
