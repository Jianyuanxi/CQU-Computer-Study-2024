# 实验指导：基于 Docker 的 Kafka + Python + Flink 实时数据分析流水线

## 实验概述

本实验使用 **Docker 容器化技术**构建一个完整的数据处理流水线：**Python 生成购物行为数据 → Kafka 消息队列 → Flume 采集数据 → MySQL 存储 → Flink 实时分析 → HTML 可视化看板**。

**适用课程**：大数据技术原理与应用、实时数据处理  
**环境要求**：Docker、Docker Compose  
**技术栈**：Python 3.x、Apache Kafka、MySQL、Apache Flink

---

## 环境准备

### 1. 安装 Docker 和 Docker Compose

```bash
# 检查 Docker 版本
docker --version
# Docker version 24.0+

# 检查 Docker Compose 版本
docker compose version
# Docker Compose version 2.20+
```

### 2. 创建项目目录结构

```bash
mkdir -p ~/data-pipeline/{scripts,config,data/{kafka,mysql}}
cd ~/data-pipeline
```

---

## 3.2.1 任务一：Python脚本生成购物行为数据

### 实验目标
编写 Python 脚本模拟电商系统生成用户购物行为数据，并发送到 Kafka。

### 实验步骤

#### 1. 创建 Python 虚拟环境

```bash
cd ~/data-pipeline
python -m venv venv
source venv/bin/activate  # Linux/Mac
# 或 venv\Scripts\activate  # Windows
```

#### 2. 安装依赖

```bash
pip install kafka-python
```

#### 3. 编写数据生成脚本

创建文件 `scripts/generate_shopping_data.py`：

```python
#coding:utf-8
###########################################
# 数据说明：
# rowkey：随机的两位数 + 当前时间戳，并要确保该rowkey在表数据中唯一。
# 列定义：行健，用户名，年龄，性别，商品ID，价格，门店ID，购物行为，电话，邮箱，购买日期
#
# 示例数据：
# 421564974572,Sgxrp,20,woman,152121,297.64,313015,scan,15516056688,JbwLDQmzwP@qq.com,2019-08-01
# 601564974572,Lbeuo,43,man,220902,533.13,313016,pv,15368953106,ezfrJSluoR@163.com,2019-08-05
###########################################
import random
import string
import time
import json
from kafka import KafkaProducer

# Kafka 配置
KAFKA_BOOTSTRAP_SERVERS = ['localhost:9092']
KAFKA_TOPIC = 'shopping-data'

# 大小写字母
alphabet_upper_list = string.ascii_uppercase
alphabet_lower_list = string.ascii_lowercase

# 放置生成的并且不存在的rowkey
rowkey_tmp_list = []

def get_random(instr, length):
    """随机生成指定位数的字符串"""
    res = random.sample(instr, length)
    result = ''.join(res)
    return result

def get_random_rowkey():
    """制作rowkey：两位数字 + 10位时间戳"""
    while True:
        num = random.randint(0, 99)
        timestamp = int(time.time())
        pre_rowkey = str(num).zfill(2) + str(timestamp)
        if pre_rowkey not in rowkey_tmp_list:
            rowkey_tmp_list.append(pre_rowkey)
            break
    return pre_rowkey

def get_random_name(length):
    """创建用户名"""
    name = string.capwords(get_random(alphabet_lower_list, length))
    return name

def get_random_age():
    """获取年龄"""
    return str(random.randint(18, 60))

def get_random_sex():
    """获取性别"""
    return random.choice(["woman", "man"])

def get_random_goods_no():
    """获取商品ID"""
    goods_no_list = ["220902", "430031", "550012", "650012", "532120",
                     "230121", "250983", "480071", "580016", "950013", 
                     "152121", "230121"]
    return random.choice(goods_no_list)

def get_random_goods_price():
    """获取商品价格（浮点型）"""
    price_int = random.randint(1, 999)
    price_decimal = random.randint(1, 99)
    goods_price = str(price_int) + "." + str(price_decimal)
    return goods_price

def get_random_store_id():
    """获取门店ID"""
    store_id_list = ["313012", "313013", "313014", "313015", "313016",
                     "313017", "313018", "313019", "313020", "313021", 
                     "313022", "313023"]
    return random.choice(store_id_list)

def get_random_goods_type():
    """获取购物行为类型"""
    goods_type_list = ["pv", "buy", "cart", "fav", "scan"]  # 点击、购买、加购、收藏、浏览
    return random.choice(goods_type_list)

def get_random_tel():
    """获取电话号码"""
    pre_list = ["130", "131", "132", "133", "134", "135", "136", "137", "138", "139",
                "147", "150", "151", "152", "153", "155", "156", "157", "158", "159", 
                "186", "187", "188"]
    return random.choice(pre_list) + ''.join(random.sample('0123456789', 8))

def get_random_email(length):
    """获取邮箱名"""
    alphabet_list = alphabet_lower_list + alphabet_upper_list
    email_list = ["163.com", "126.com", "qq.com", "gmail.com", "huawei.com"]
    return get_random(alphabet_list, length) + "@" + random.choice(email_list)

def get_random_buy_time():
    """获取商品购买日期（统计最近7天数据）"""
    buy_time_list = ["2019-08-01", "2019-08-02", "2019-08-03", "2019-08-04", 
                     "2019-08-05", "2019-08-06", "2019-08-07"]
    return random.choice(buy_time_list)

def get_random_record():
    """生成一条数据"""
    return get_random_rowkey() + "," + get_random_name(5) + "," + get_random_age() + \
           "," + get_random_sex() + "," + get_random_goods_no() + "," + \
           get_random_goods_price() + "," + get_random_store_id() + "," + \
           get_random_goods_type() + "," + get_random_tel() + "," + \
           get_random_email(10) + "," + get_random_buy_time()

def create_kafka_producer():
    """创建 Kafka 生产者"""
    return KafkaProducer(
        bootstrap_servers=KAFKA_BOOTSTRAP_SERVERS,
        value_serializer=lambda v: json.dumps(v).encode('utf-8'),
        key_serializer=lambda v: str(v).encode('utf-8')
    )

def generate_batch_data(producer, batch_size=100, interval=1):
    """批量生成并发送数据"""
    print(f"开始生成购物行为数据，每批 {batch_size} 条，间隔 {interval} 秒")
    print(f"Kafka Topic: {KAFKA_TOPIC}")
    print("按 Ctrl+C 停止...")
    print("-" * 60)
    
    try:
        batch_count = 0
        total_count = 0
        
        while True:
            batch_count += 1
            print(f"\n--- 批次 {batch_count} ---")
            
            for i in range(batch_size):
                record = get_random_record()
                fields = record.split(',')
                
                # 构建 JSON 对象
                data = {
                    'rowkey': fields[0],
                    'username': fields[1],
                    'age': int(fields[2]),
                    'sex': fields[3],
                    'goods_no': fields[4],
                    'price': float(fields[5]),
                    'store_id': fields[6],
                    'action': fields[7],
                    'phone': fields[8],
                    'email': fields[9],
                    'buy_date': fields[10]
                }
                
                # 发送到 Kafka
                producer.send(
                    KAFKA_TOPIC,
                    key=data['rowkey'],
                    value=data
                )
                
                total_count += 1
                print(f"[{data['buy_date']}] {data['username']}, {data['sex']}, "
                      f"goods={data['goods_no']}, ¥{data['price']}, {data['action']}")
            
            producer.flush()
            print(f"✓ 批次 {batch_count} 完成，已发送 {batch_size} 条，累计 {total_count} 条")
            time.sleep(interval)
            
    except KeyboardInterrupt:
        print(f"\n停止数据生成，总计发送 {total_count} 条数据")

def main():
    """主函数"""
    print("=" * 60)
    print("购物行为数据生成器")
    print("=" * 60)
    print("数据字段：rowkey, username, age, sex, goods_no, price, store_id, action, phone, email, buy_date")
    print("行为类型：pv=点击, buy=购买, cart=加购, fav=收藏, scan=浏览")
    print("=" * 60)
    
    producer = create_kafka_producer()
    
    try:
        generate_batch_data(producer, batch_size=50, interval=2)
    finally:
        producer.close()

if __name__ == '__main__':
    main()
```

#### 4. 运行测试

```bash
# 确保 Kafka 容器已启动（见任务二）
python scripts/generate_shopping_data.py
```

**预期输出**：

```
============================================================
购物行为数据生成器
============================================================
数据字段：rowkey, username, age, sex, goods_no, price, store_id, action, phone, email, buy_date
行为类型：pv=点击, buy=购买, cart=加购, fav=收藏, scan=浏览
============================================================
开始生成购物行为数据，每批 50 条，间隔 2 秒
Kafka Topic: shopping-data
按 Ctrl+C 停止...
------------------------------------------------------------

--- 批次 1 ---
[2019-08-01] Sgxrp, woman, goods=152121, ¥297.64, scan
[2019-08-05] Lbeuo, man, goods=220902, ¥533.13, pv
...
✓ 批次 1 完成，已发送 50 条，累计 50 条
```

### 验证方法

```bash
# 使用 Kafka 自带工具验证消息
docker exec -it kafka kafka-console-consumer \
    --bootstrap-server localhost:9092 \
    --topic shopping-data \
    --from-beginning \
    --max-messages 5
```

### 数据字段说明

| 字段名 | 类型 | 说明 | 示例 |
|--------|------|------|------|
| rowkey | string | 行键（两位数字+时间戳） | 421564974572 |
| username | string | 用户名（5位字母） | Sgxrp |
| age | int | 年龄 | 20 |
| sex | string | 性别 | woman/man |
| goods_no | string | 商品ID | 152121 |
| price | float | 价格 | 297.64 |
| store_id | string | 门店ID | 313015 |
| action | string | 行为类型 | pv/buy/cart/fav/scan |
| phone | string | 电话 | 15516056688 |
| email | string | 邮箱 | xxx@qq.com |
| buy_date | string | 购买日期 | 2019-08-01 |

### 实验思考题

1. rowkey 的设计为什么要包含时间戳？如何保证唯一性？
2. 为什么使用 JSON 格式而不是 CSV 格式传输数据？
3. 行为类型（action）中的 pv、buy、cart、fav、scan 分别代表什么含义？

---

## 3.2.2 任务二：配置 Kafka

### 实验目标
使用 Docker 部署 Kafka 服务，创建实验所需的 Topic。

### 实验步骤

#### 1. 创建 Docker Compose 文件

创建文件 `docker-compose.yml`：

```yaml
services:
  # Zookeeper 服务
  zookeeper:
    image: confluentinc/cp-zookeeper:7.4.0
    container_name: zookeeper
    environment:
      ZOOKEEPER_CLIENT_PORT: 2181
      ZOOKEEPER_TICK_TIME: 2000
    ports:
      - "2181:2181"
    networks:
      - data-pipeline

  # Kafka 服务
  # 关键：双 listener。EXTERNAL 给宿主机（Windows 上的 Python 脚本），
  # INTERNAL 给容器内其它服务。两者必须使用不同端口，否则 Kafka 启动报
  # "Each listener must have a different port"。
  kafka:
    image: confluentinc/cp-kafka:7.4.0
    container_name: kafka
    depends_on:
      - zookeeper
    ports:
      - "9092:9092"                      # 宿主机访问端口
    environment:
      KAFKA_BROKER_ID: 1
      KAFKA_ZOOKEEPER_CONNECT: zookeeper:2181
      KAFKA_LISTENER_SECURITY_PROTOCOL_MAP: INTERNAL:PLAINTEXT,EXTERNAL:PLAINTEXT
      KAFKA_LISTENERS: INTERNAL://0.0.0.0:9093,EXTERNAL://0.0.0.0:9092
      KAFKA_ADVERTISED_LISTENERS: INTERNAL://kafka:9093,EXTERNAL://localhost:9092
      KAFKA_INTER_BROKER_LISTENER_NAME: INTERNAL
      KAFKA_OFFSETS_TOPIC_REPLICATION_FACTOR: 1
      KAFKA_TRANSACTION_STATE_LOG_MIN_ISR: 1
      KAFKA_TRANSACTION_STATE_LOG_REPLICATION_FACTOR: 1
      KAFKA_GROUP_INITIAL_REBALANCE_DELAY_MS: 0
      KAFKA_AUTO_CREATE_TOPICS_ENABLE: "false"
    volumes:
      - kafka-data:/var/lib/kafka/data
    networks:
      - data-pipeline

  # MySQL 服务
  mysql:
    image: mysql:8.0
    container_name: mysql
    ports:
      - "3306:3306"
    environment:
      MYSQL_ROOT_PASSWORD: root123
      MYSQL_DATABASE: order_data
      MYSQL_USER: flink_user
      MYSQL_PASSWORD: flink_password
    volumes:
      - mysql-data:/var/lib/mysql
      - ./config/init.sql:/docker-entrypoint-initdb.d/init.sql
    networks:
      - data-pipeline

  # Flume 服务（可选组件，本实验采集由 Python 消费者完成，见任务三）
  # 该镜像的配置文件必须挂载到 /opt/flume-config，且需要 FLUME_AGENT_NAME 环境变量
  flume:
    image: probablyfine/flume:latest
    container_name: flume
    depends_on:
      - kafka
      - mysql
    volumes:
      - ./config/flume.conf:/opt/flume-config/flume.conf
      - ./config/mysql-connector.jar:/opt/flume/lib/mysql-connector.jar
    environment:
      - FLUME_AGENT_NAME=agent
    networks:
      - data-pipeline

networks:
  data-pipeline:
    driver: bridge

volumes:
  kafka-data:
  mysql-data:
```

#### 2. 启动服务

```bash
# 启动所有服务（后台运行）
docker compose up -d

# 查看服务状态
docker compose ps

# 查看日志
docker compose logs kafka
```

#### 3. 创建 Kafka Topic

```bash
# 进入 Kafka 容器
docker exec -it kafka bash

# 创建 shopping-data Topic
kafka-topics --create \
    --bootstrap-server localhost:9092 \
    --topic shopping-data \
    --partitions 3 \
    --replication-factor 1

# 查看 Topic 列表
kafka-topics --list --bootstrap-server localhost:9092

# 查看 Topic 详情
kafka-topics --describe --bootstrap-server localhost:9092 --topic shopping-data
```

#### 4. 快速创建 Topic 脚本

创建文件 `config/create-topics.sh`：

```bash
#!/bin/bash

docker exec -it kafka kafka-topics --create \
    --bootstrap-server localhost:9092 \
    --topic shopping-data \
    --partitions 3 \
    --replication-factor 1

docker exec -it kafka kafka-topics --create \
    --bootstrap-server localhost:9092 \
    --topic flume-events \
    --partitions 3 \
    --replication-factor 1

echo "Topics created successfully!"
docker exec -it kafka kafka-topics --list --bootstrap-server localhost:9092
```

```bash
chmod +x config/create-topics.sh
./config/create-topics.sh
```

### 验证测试

```bash
# 测试生产消息
docker exec -it kafka kafka-console-producer \
    --bootstrap-server localhost:9092 \
    --topic test
> hello
> world

# 测试消费消息（另开终端）
docker exec -it kafka kafka-console-consumer \
    --bootstrap-server localhost:9092 \
    --topic test --from-beginning
```

### 实验思考题

1. Kafka 中 Topic 的 Partition 有什么作用？为什么要设置多个分区？
2. Docker Compose 中的 `depends_on` 有什么作用？能保证服务启动顺序吗？

---

## 3.2.3 任务三：配置 Flume 采集数据

### 实验目标
使用 Flume 的 Kafka Source 消费 `shopping-data`，通过 JDBC Sink 写入 MySQL。

### 数据流架构

```
Kafka(shopping-data) → Flume KafkaSource → MemoryChannel → JdbcSink → MySQL(shopping_records)
```

### 关键前提：Flume 官方发行版没有 JDBC Sink

Flume 自带的 Sink 只有 Logger、HDFS、Avro、File Roll、Kafka、HBase、Elasticsearch、Morphline、HTTP、Custom 等，
**不含 `org.apache.flume.sink.jdbc.JdbcSink`**。镜像里的 `flume-jdbc-channel` 是 Channel（用于事件持久化），不是 Sink。
直接按 `org.apache.flume.sink.jdbc.JdbcSink` 配置会报：

```
Caused by: java.lang.ClassNotFoundException: org.apache.flume.sink.jdbc.JdbcSink
```

第三方 SQL Sink（keedio / apache 坐标）在镜像源中均为 404。因此本实验**自行实现一个最小 JDBC Sink** 并编译挂载，
这是让 Flume 真正直写 MySQL 的唯一可行方式。

### 步骤 1：启动 Flume 容器

`docker-compose.yml` 中 Flume 服务（镜像 `probablyfine/flume:latest`）：

```yaml
  flume:
    image: probablyfine/flume:latest
    container_name: flume
    depends_on:
      - kafka
      - mysql
    volumes:
      - ./config/flume.conf:/opt-flume-config/flume.conf
      - ./config/log4j.properties:/opt-flume-config/log4j.properties
      - ./config/mysql-connector.jar:/opt/flume/lib/mysql-connector.jar
      - ./config/flume-jdbc-sink.jar:/opt/flume/lib/flume-jdbc-sink.jar
    environment:
      - FLUME_AGENT_NAME=agent
    networks:
      - data-pipeline
```

两个必须点：配置目录固定为 `/opt-flume-config`（镜像入口脚本硬编码），并设置 `FLUME_AGENT_NAME`。
MySQL 驱动从镜像源下载后放到 `config/mysql-connector.jar`：

```bash
BASE="https://repo.huaweicloud.com/repository/maven"
curl -sSLO "$BASE/com/mysql/mysql-connector-j/8.0.33/mysql-connector-j-8.0.33.jar"
mv mysql-connector-j-8.0.33.jar config/mysql-connector.jar
```

### 步骤 2：编写并编译 JDBC Sink

项目文件 `flume-src/src/org/apache/flume/sink/jdbc/JdbcSink.java`（包名与类名必须与配置一致）：

```java
package org.apache.flume.sink.jdbc;

import org.apache.flume.*;
import org.apache.flume.conf.Configurable;
import org.apache.flume.sink.AbstractSink;

public class JdbcSink extends AbstractSink implements Configurable {
    private static final String INSERT_SQL =
        "INSERT INTO shopping_records " +
        "(rowkey, username, age, sex, goods_no, price, store_id, action, phone, email, buy_date) " +
        "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) " +
        "ON DUPLICATE KEY UPDATE username = VALUES(username), price = VALUES(price)";

    @Override
    public void configure(Context context) {
        this.url = context.getString("connection.url");
        this.user = context.getString("connection.user");
        this.password = context.getString("connection.password");
    }

    @Override
    public synchronized void start() {
        Class.forName("com.mysql.cj.jdbc.Driver");
        conn = DriverManager.getConnection(url, user, password);
        stmt = conn.prepareStatement(INSERT_SQL);
    }

    @Override
    public Status process() {
        Transaction tx = getChannel().getTransaction();
        tx.begin();
        try {
            Event event = getChannel().take();
            if (event == null) {
                tx.commit();
                return Status.BACKOFF;
            }
            String body = new String(event.getBody(), StandardCharsets.UTF_8);
            // 解析 JSON 字段并绑定 11 个占位符（完整实现见项目源文件）
            stmt.setString(1, extract(body, "rowkey"));
            // ... age / price 需转换为 int / double
            stmt.executeUpdate();
            tx.commit();
            return Status.READY;
        } catch (Exception e) {
            tx.rollback();
            return Status.BACKOFF;
        } finally {
            tx.close();
        }
    }
}
```

编译（需要 Flume 的 API jar；`Event/EventDeliveryException` 在 `flume-ng-sdk` 中）：

```bash
cd ~/data-pipeline
docker cp flume:/opt/flume/lib flume-src/full-lib     # 104 个依赖 jar
cd flume-src
mkdir -p classes
javac -encoding UTF-8 --release 8 -cp "full-lib/*" -d classes \
      src/org/apache/flume/sink/jdbc/JdbcSink.java
jar cf flume-jdbc-sink.jar -C classes .
cp flume-jdbc-sink.jar ../config/
```

### 步骤 3：配置 flume.conf

创建 `config/flume.conf`（容器内使用 Kafka INTERNAL listener `kafka:9093`）：

```properties
agent.sources = kafka-source
agent.channels = memory-channel
agent.sinks = mysql-sink

agent.sources.kafka-source.type = org.apache.flume.source.kafka.KafkaSource
agent.sources.kafka-source.kafka.bootstrap.servers = kafka:9093
agent.sources.kafka-source.kafka.topics = shopping-data
agent.sources.kafka-source.kafka.consumer.group.id = flume-consumer-group
agent.sources.kafka-source.batchSize = 100
agent.sources.kafka-source.batchDurationMillis = 2000

agent.channels.memory-channel.type = memory
agent.channels.memory-channel.capacity = 10000
agent.channels.memory-channel.transactionCapacity = 1000

agent.sinks.mysql-sink.type = org.apache.flume.sink.jdbc.JdbcSink
agent.sinks.mysql-sink.connection.url = jdbc:mysql://mysql:3306/order_data?useSSL=false&serverTimezone=UTC
agent.sinks.mysql-sink.connection.user = flink_user
agent.sinks.mysql-sink.connection.password = flink_password

agent.sources.kafka-source.channels = memory-channel
agent.sinks.mysql-sink.channel = memory-channel
```

同时提供 `config/log4j.properties`，否则容器日志只有 log4j 警告，看不到 Sink 状态：

```properties
log4j.rootLogger=INFO, console
log4j.appender.console=org.apache.log4j.ConsoleAppender
log4j.appender.console.target=System.out
log4j.appender.console.layout=org.apache.log4j.PatternLayout
log4j.appender.console.layout.ConversionPattern=%d{HH:mm:ss} %-5p %c{1} - %m%n
```

### 步骤 4：启动并验证

```bash
docker compose up -d flume
docker logs flume 2>&1 | grep -iE "JdbcSink|ClassNotFound"
# INFO DefaultSinkFactory - Creating instance of sink: mysql-sink, type: org.apache.flume.sink.jdbc.JdbcSink
# INFO JdbcSink - JdbcSink started, url=jdbc:mysql://mysql:3306/order_data...
```

数据写入验证（持续生成数据后两次采样）：

```bash
docker exec mysql mysql -uflink_user -pflink_password -N \
  -e "USE order_data; SELECT COUNT(*) FROM shopping_records;"
```

**实测**：20 秒内 `shopping_records` 从 **180 → 280** 行，Flume 日志无 `process failed`。

### 备选方案：Python 消费者

若无法编译 Sink（缺少 JDK），可用 `scripts/kafka_consumer.py`（kafka-python + mysql-connector）
完成同样的采集工作，效果等价：

```bash
python scripts/kafka_consumer.py
```

### 常见问题

| 现象 | 原因 | 解决 |
|------|------|------|
| `Flume config file not mounted in /opt-flume-config` | 镜像入口硬编码配置目录 | 挂载到 `/opt-flume-config` 并设 `FLUME_AGENT_NAME` |
| `ClassNotFoundException: org.apache.flume.sink.jdbc.JdbcSink` | 官方无 JDBC Sink | 编译并挂载自研 Sink jar |
| 日志只有 log4j WARN | 缺少 log4j.properties | 挂载 `log4j.properties` |
| Sink 启动即报驱动错误 | 缺 MySQL 驱动 | `mysql-connector-j` 放入 `/opt/flume/lib` |
| 编译报 `找不到 EventDeliveryException` | 只拷了 core jar | 拷完整 `lib` 作为 classpath |

### 实验思考题

1. 为什么 Flume 官方不提供 JDBC Sink？生产环境通常如何把 Flume 数据落到数据库？
2. Flume 的 Channel 在“Kafka → MySQL”链路中起到什么作用？Memory 与 File Channel 如何取舍？
3. 自研 Sink 中 `tx.commit()` / `tx.rollback()` 的位置对数据一致性有什么影响？
---

## 3.2.4 任务四：MySQL 中准备结果表与维度表数据

### 实验目标
在 MySQL 容器中创建并初始化 Flink 分析所需的结果表和维度表。

### 实验步骤

#### 1. 创建初始化 SQL 脚本

创建文件 `config/init.sql`：

```sql
-- 创建数据库
CREATE DATABASE IF NOT EXISTS order_data 
    DEFAULT CHARACTER SET utf8mb4 
    DEFAULT COLLATE utf8mb4_unicode_ci;

-- 使用数据库
USE order_data;

-- ============================================
-- 原始购物行为表（Python 脚本写入目标）
-- ============================================
CREATE TABLE IF NOT EXISTS shopping_records (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    rowkey VARCHAR(50) NOT NULL UNIQUE,
    username VARCHAR(50),
    age INT,
    sex VARCHAR(10),
    goods_no VARCHAR(20),
    price DECIMAL(10, 2),
    store_id VARCHAR(20),
    action VARCHAR(20),
    phone VARCHAR(20),
    email VARCHAR(100),
    buy_date DATE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_goods_no (goods_no),
    INDEX idx_store_id (store_id),
    INDEX idx_action (action),
    INDEX idx_buy_date (buy_date)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ============================================
-- 维度表
-- ============================================

-- 用户维度表
CREATE TABLE IF NOT EXISTS dim_users (
    user_id INT PRIMARY KEY,
    user_name VARCHAR(50),
    user_level VARCHAR(20) DEFAULT 'normal',
    register_date DATE,
    status VARCHAR(20) DEFAULT 'active'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- 商品维度表
CREATE TABLE IF NOT EXISTS dim_products (
    product_id INT PRIMARY KEY,
    product_name VARCHAR(100),
    category VARCHAR(50),
    price DECIMAL(10, 2),
    stock INT DEFAULT 0,
    status VARCHAR(20) DEFAULT 'active'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ============================================
-- 结果表（Flink 输出目标）
-- ============================================

-- 用户行为统计表
CREATE TABLE IF NOT EXISTS agg_user_action_stats (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    username VARCHAR(50),
    stat_date DATE NOT NULL,
    stat_hour TINYINT NOT NULL,
    total_actions INT DEFAULT 0,
    buy_count INT DEFAULT 0,
    pv_count INT DEFAULT 0,
    cart_count INT DEFAULT 0,
    fav_count INT DEFAULT 0,
    scan_count INT DEFAULT 0,
    total_amount DECIMAL(15, 2) DEFAULT 0,
    avg_amount DECIMAL(10, 2) DEFAULT 0,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY uk_username_date_hour (username, stat_date, stat_hour)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- 商品销售统计表
CREATE TABLE IF NOT EXISTS agg_goods_stats (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    goods_no VARCHAR(20) NOT NULL,
    stat_date DATE NOT NULL,
    stat_hour TINYINT NOT NULL,
    total_sales INT DEFAULT 0,
    total_revenue DECIMAL(15, 2) DEFAULT 0,
    avg_price DECIMAL(10, 2) DEFAULT 0,
    buy_count INT DEFAULT 0,
    pv_count INT DEFAULT 0,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY uk_goods_date_hour (goods_no, stat_date, stat_hour)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- 门店销售统计表
CREATE TABLE IF NOT EXISTS agg_store_stats (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    store_id VARCHAR(20) NOT NULL,
    stat_date DATE NOT NULL,
    stat_hour TINYINT NOT NULL,
    total_orders INT DEFAULT 0,
    total_revenue DECIMAL(15, 2) DEFAULT 0,
    avg_order_amount DECIMAL(10, 2) DEFAULT 0,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY uk_store_date_hour (store_id, stat_date, stat_hour)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ============================================
-- 初始化维度数据
-- ============================================

-- 插入用户维度数据（100个用户）
INSERT INTO dim_users (user_id, user_name, user_level, register_date, status) VALUES
(10001, '用户_10001', 'vip', '2024-01-01', 'active'),
(10002, '用户_10002', 'normal', '2024-01-01', 'active'),
(10003, '用户_10003', 'normal', '2024-01-02', 'active'),
(10004, '用户_10004', 'vip', '2024-01-02', 'active'),
(10005, '用户_10005', 'normal', '2024-01-03', 'active')
ON DUPLICATE KEY UPDATE user_name=VALUES(user_name);

-- 插入商品维度数据（50个商品）
INSERT INTO dim_products (product_id, product_name, category, price, stock, status) VALUES
(2001, '商品_A001', '电子产品', 299.00, 100, 'active'),
(2002, '商品_A002', '电子产品', 399.00, 50, 'active'),
(2003, '商品_B001', '服装', 99.00, 200, 'active'),
(2004, '商品_B002', '服装', 199.00, 150, 'active'),
(2005, '商品_C001', '食品', 29.00, 500, 'active')
ON DUPLICATE KEY UPDATE product_name=VALUES(product_name);
```

#### 2. 重启 MySQL 容器初始化

```bash
# 删除旧容器并重新创建
docker compose down mysql
docker compose up -d mysql

# 查看初始化日志
docker compose logs mysql | grep -i "init"
```

#### 3. 验证数据

```bash
# 进入 MySQL 容器
docker exec -it mysql mysql -u flink_user -pflink_password

# 查看数据库
USE order_data;
SHOW TABLES;

# 检查表结构
DESCRIBE order_records;
DESCRIBE dim_users;
DESCRIBE agg_user_stats;

# 检查维度数据
SELECT * FROM dim_users;
SELECT * FROM dim_products;
```

### 实验思考题

1. 什么是维度表？它与事实表有什么区别？
2. 为什么需要在 `order_records` 表上创建索引？哪些字段适合创建索引？

---

## 3.2.5 任务五：使用 Flink 进行实时流式分析

### 实验目标
Flink 常驻作业直接消费 Kafka 数据，按 **10 秒事件时间滚动窗口** 聚合，并**实时写入 MySQL 结果表**。
作业提交后持续运行，Kafka 有新数据即产生新窗口结果，无需人工触发。

### 数据流架构

```
Kafka(shopping-data)
   │  event_time + Watermark(2s)
   ▼
Flink SQL 流作业（3 个常驻作业）
   │  TUMBLE 10 秒滚动窗口 + CASE WHEN 条件聚合
   ▼
MySQL(agg_goods_stream / agg_store_stream / agg_user_stream)
   │  记录（window_start, window_end）
   ▼
HTML 看板（读取流式结果表）
```

### 依赖准备

| 组件 | 版本 | 用途 |
|------|------|------|
| Flink | 1.18.1（scala 2.12） | 流式计算引擎 |
| flink-sql-connector-kafka | 3.1.0-1.18 | Kafka source（含 shaded client） |
| flink-connector-jdbc | 3.1.2-1.18 | MySQL sink（upsert） |
| flink-json | 1.18.1 | JSON 反序列化 |
| mysql-connector-j | 8.0.33 | JDBC 驱动 |

```bash
mkdir -p ~/data-pipeline/flink-jars && cd ~/data-pipeline/flink-jars
BASE="https://repo.huaweicloud.com/repository/maven"
curl -sSLO "$BASE/org/apache/flink/flink-sql-connector-kafka/3.1.0-1.18/flink-sql-connector-kafka-3.1.0-1.18.jar"
curl -sSLO "$BASE/org/apache/flink/flink-connector-jdbc/3.1.2-1.18/flink-connector-jdbc-3.1.2-1.18.jar"
curl -sSLO "$BASE/org/apache/flink/flink-json/1.18.1/flink-json-1.18.1.jar"
curl -sSLO "$BASE/com/mysql/mysql-connector-j/8.0.33/mysql-connector-j-8.0.33.jar"
ls -l   # 每个 jar 均应为合法 JAR（KB~MB 级），若只有几百字节说明被网关拦截
```

### 步骤 1：启动容器化 Flink 1.18 集群

Flink 1.18 发行包（含 Java 17 的 flink 镜像通用）挂载进容器运行，规避 Windows 下的
classpath 分隔符与内存探测问题：

```bash
# JobManager
MSYS_NO_PATHCONV=1 docker run -d --name flink118-jm \
  --network data-pipeline_data-pipeline --network-alias jobmanager \
  -p 8081:8081 \
  -v "C:/Users/Lenovo/data-pipeline/flink-1.18.1:/opt/flink118" \
  -v "C:/Users/Lenovo/data-pipeline/flink:/sql" \
  --workdir /opt/flink118 --entrypoint /opt/java/openjdk/bin/java flink:latest \
  -Xmx1000m -cp "lib/*" \
  org.apache.flink.runtime.entrypoint.StandaloneSessionClusterEntrypoint --configDir conf

# TaskManager（3 个槽位，够 3 个流作业）
MSYS_NO_PATHCONV=1 docker run -d --name flink118-tm \
  --network data-pipeline_data-pipeline --network-alias taskmanager \
  -v "C:/Users/Lenovo/data-pipeline/flink-1.18.1:/opt/flink118" \
  --entrypoint sh flink:latest -c "exec /opt/flink118/bin/taskmanager.sh start-foreground"

# SQL Gateway（提交作业用，需显式配置 REST）
MSYS_NO_PATHCONV=1 docker run -d --name flink118-sqlgw \
  --network data-pipeline_data-pipeline -p 8083:8083 \
  -v "C:/Users/Lenovo/data-pipeline/flink-1.18.1:/opt/flink118" \
  -v "C:/Users/Lenovo/data-pipeline/flink:/sql" \
  --entrypoint sh flink:latest -c "exec /opt/flink118/bin/sql-gateway.sh start-foreground"
```

`conf/flink-conf.yaml` 关键项（必须使用 LF 换行，Windows 下务必用 Python 写入）：

```yaml
jobmanager.rpc.address: jobmanager
jobmanager.bind-host: 0.0.0.0
rest.address: jobmanager
rest.bind-address: 0.0.0.0
taskmanager.host: taskmanager
taskmanager.numberOfTaskSlots: 3
taskmanager.memory.process.size: 1728m
sql-gateway.endpoint.rest.address: 0.0.0.0
sql-gateway.endpoint.rest.port: 8083
```

验证：

```bash
curl http://localhost:8081/overview
# {"taskmanagers":1,"slots-total":3,"slots-available":3,...}
curl -o /dev/null -w "%{http_code}\n" http://localhost:8083/v1/info   # 200
```

### 步骤 2：创建流式结果表

```bash
docker exec -i mysql mysql -uflink_user -pflink_password < config/stream_tables.sql
```

表结构要点：**主键包含 `window_start`**，与 Flink JDBC sink 的 `PRIMARY KEY (...) NOT ENFORCED`
对应，保证窗口结果按主键 upsert：

```sql
CREATE TABLE agg_goods_stream (
    window_start DATETIME(3) NOT NULL,
    window_end   DATETIME(3) NOT NULL,
    goods_no     VARCHAR(20) NOT NULL,
    total_sales  BIGINT DEFAULT 0,
    total_revenue DECIMAL(15,2) DEFAULT 0,
    avg_price    DECIMAL(10,2) DEFAULT NULL,
    updated_at   TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (window_start, goods_no)
);
```

### 步骤 3：编写流式 SQL 作业

`flink/stream_goods.sql`（门店、用户作业结构相同）：

```sql
SET 'execution.runtime-mode' = 'streaming';
SET 'execution.checkpointing.interval' = '10s';

CREATE TABLE shopping_source (
  rowkey STRING, username STRING, age INT, sex STRING, goods_no STRING,
  price DOUBLE, store_id STRING, action STRING, phone STRING,
  email STRING, buy_date STRING,
  event_time TIMESTAMP(3),
  WATERMARK FOR event_time AS event_time - INTERVAL '2' SECOND
) WITH (
  'connector' = 'kafka',
  'topic' = 'shopping-data',
  'properties.bootstrap.servers' = 'kafka:9093',      -- 容器内用 INTERNAL listener
  'properties.group.id' = 'flink-stream-goods',
  'scan.startup.mode' = 'latest-offset',
  'format' = 'json',
  'json.timestamp-format.standard' = 'SQL'
);

CREATE TABLE goods_stream_sink (
  window_start TIMESTAMP(3), window_end TIMESTAMP(3), goods_no STRING,
  total_sales BIGINT, total_revenue DOUBLE, avg_price DOUBLE,
  PRIMARY KEY (window_start, goods_no) NOT ENFORCED
) WITH (
  'connector' = 'jdbc',
  'url' = 'jdbc:mysql://mysql:3306/order_data?useSSL=false&serverTimezone=Asia/Shanghai',
  'table-name' = 'agg_goods_stream',
  'username' = 'flink_user', 'password' = 'flink_password',
  'sink.buffer-flush.interval' = '1s'
);

INSERT INTO goods_stream_sink
SELECT window_start, window_end, goods_no,
  SUM(CASE WHEN action = 'buy' THEN 1 ELSE 0 END),
  SUM(CASE WHEN action = 'buy' THEN price ELSE 0 END),
  AVG(CASE WHEN action = 'buy' THEN price ELSE NULL END)
FROM TABLE(TUMBLE(TABLE shopping_source, DESCRIPTOR(event_time), INTERVAL '10' SECOND))
GROUP BY window_start, window_end, goods_no;
```

三个作业：`stream_goods.sql`（商品）、`stream_store.sql`（门店）、`stream_user.sql`（用户行为）。

### 步骤 4：提交常驻流作业

SQL Gateway 的 session 关闭会取消作业，因此用脚本提交后保持会话常驻：

```bash
python scripts/submit_stream_jobs.py > logs/submit.log 2>&1 &
```

脚本通过 REST 逐条提交（每个 SQL 文件拆分为多条语句）：

| 接口 | 作用 |
|------|------|
| `POST /v1/sessions` | 创建会话（设置 streaming 模式） |
| `POST /v1/sessions/{sid}/statements` | 提交 SET / CREATE TABLE / INSERT |
| `GET /v1/sessions/{sid}/operations/{op}/status` | 轮询作业状态 |

验证作业：

```bash
curl -s http://localhost:8081/jobs/overview
# stream-goods-stats  RUNNING
# stream-store-stats  RUNNING
# stream-user-stats   RUNNING
```

> 注意：3 个流作业各占 1 个 slot，`taskmanager.numberOfTaskSlots` 必须 ≥ 3，
> 否则后提交的作业会反复 RESTARTING。

### 步骤 5：持续产生数据并验证实时性

```bash
python scripts/generate_shopping_data.py 0 0.2 > logs/generator.log 2>&1 &
```

数据带 `event_time`（当前时间），供窗口与 Watermark 使用。约 15 秒后开始出结果。

```bash
docker exec mysql mysql -uflink_user -pflink_password -e "
USE order_data;
SELECT window_start, goods_no, total_sales, ROUND(total_revenue,2) revenue
FROM agg_goods_stream ORDER BY window_start DESC LIMIT 5;"
```

**实测两次采样（间隔 30 秒）**：

| 采样时刻 | 商品窗口结果行数 | 最新窗口 | 用户窗口结果行数 |
|----------|------------------|----------|------------------|
| T0 | 53 | 00:58:30 | 193 |
| T0 + 30s | 84 | 00:59:00 | 392 |

行数与窗口时间持续推进，证明作业为**常驻流式处理**，而非一次性批处理。

### 流式与批处理对照

| 维度 | 批处理（对照） | 本次流式方案 |
|------|----------------|--------------|
| 数据接入 | 先导出 CSV | Kafka 直连，持续消费 |
| 触发方式 | 手动跑一次 | 常驻作业，自动触发 |
| 时间语义 | 无 | 事件时间 + Watermark(2s) |
| 结果形态 | 全量重算 | 每 10 秒窗口增量 upsert |
| 作业生命周期 | 跑完退出 | 持续 RUNNING |

### 常见问题（本次实验实际遇到）

| 现象 | 原因 | 解决 |
|------|------|------|
| `Each listener must have a different port` | Kafka 双 listener 同端口 | INTERNAL 9093 / EXTERNAL 9092 |
| Flink 启动找不到主类 | MSYS 下 classpath 用 `:` 分隔 | 容器内运行 / 或使用 `;` |
| `task.heap.size is not set` | 手工 java 启动未走官方脚本 | 用 `bin/taskmanager.sh start-foreground` |
| 内存配置不生效 | conf 被写成 CRLF | Python 以 `newline='\n'` 重写 |
| 作业 RESTARTING | slot 不足 | `numberOfTaskSlots: 3` |
| Gateway 启动即退出 | 未配置 REST endpoint | 显式设置 address/port |

### 实验思考题

1. Watermark 设置为 2 秒意味着什么？设置过小或过大分别会带来什么问题？
2. 为什么流式结果表要以 `(window_start, 主键)` 作为联合主键？
3. 若数据量增大导致作业反压，可以从哪些方面优化（并行度、slot、sink 批量参数）？
---

## 3.2.6 任务六：分析结果可视化

### 实验目标
将 MySQL 结果表（`agg_goods_stats`、`agg_store_stats`、`agg_user_action_stats`）渲染为
离线可用的 HTML 数据看板，直观展示销售与用户行为分析结论。

### 实验步骤

#### 1. 准备本地 ECharts（离线可用）

看板需要图表库。为保证无网络时仍能打开，将 ECharts 下载到本地，与 `index.html` 同目录引用：

```bash
mkdir -p ~/data-pipeline/dashboard
curl -sSL -o ~/data-pipeline/dashboard/echarts.min.js \
  "https://registry.npmmirror.com/echarts/5.5.1/files/dist/echarts.min.js"
# 校验：文件应约 1MB，且以 /* Licensed to the Apache Software Foundation 开头
ls -l ~/data-pipeline/dashboard/echarts.min.js
```

#### 2. 编写看板生成脚本

创建文件 `scripts/generate_dashboard.py`（完整代码见项目目录）。核心逻辑分三步：

**① 从结果表取数（snake_case 变量命名）**

```python
def build_data():
    conn = mysql.connector.connect(**MYSQL_CONFIG)
    cur = conn.cursor()

    goods = query_all(cur, """
        SELECT goods_no, total_sales, total_revenue, avg_price
        FROM agg_goods_stats ORDER BY total_revenue DESC LIMIT 10
    """)
    stores = query_all(cur, """
        SELECT store_id, total_orders, total_revenue
        FROM agg_store_stats ORDER BY total_revenue DESC
    """)
    actions = query_all(cur, """
        SELECT COALESCE(SUM(buy_count),0), COALESCE(SUM(pv_count),0),
               COALESCE(SUM(cart_count),0), COALESCE(SUM(fav_count),0),
               COALESCE(SUM(scan_count),0)
        FROM agg_user_action_stats
    """)[0]
    users = query_all(cur, """
        SELECT username, total_actions, buy_count, total_amount
        FROM agg_user_action_stats ORDER BY total_amount DESC LIMIT 5
    """)
    totals = query_all(cur, """
        SELECT (SELECT COALESCE(SUM(total_revenue),0) FROM agg_goods_stats),
               (SELECT COALESCE(SUM(total_orders),0) FROM agg_store_stats),
               (SELECT COUNT(*) FROM agg_user_action_stats),
               (SELECT COUNT(*) FROM agg_goods_stats)
    """)[0]
    cur.close(); conn.close()
    return {'goods': [...], 'stores': [...], 'actions': [...],
            'users': [...], 'kpi': {...}}
```

**② 用 HTML 模板 + ECharts 渲染**

模板中 `__DATA__` 占位符在运行时替换为 JSON：

```python
html = HTML_TEMPLATE.replace('__DATA__', json.dumps(data, ensure_ascii=False))
with open(OUT_HTML, 'w', encoding='utf-8') as f:
    f.write(html)
```

页面结构（标题居中、40px 大字号，符合看板风格）：

```
购物行为数据分析看板
├── KPI 卡片行：总销售额 / 总订单数 / 活跃用户数 / 商品种类数
├── 商品销售额 Top10   （柱状图，渐变填充 + 数值标签）
├── 门店营收占比        （环形饼图，图例在底部）
├── 用户购物行为分布    （饼图：购买/浏览/加购/收藏/扫码）
└── 用户消费金额 Top5   （横向柱状图）
```

**③ 图表配置关键点**

```javascript
const goodsChart = echarts.init(document.getElementById('chart-goods'));
goodsChart.setOption({
  grid: {left: 60, right: 30, top: 40, bottom: 50},
  tooltip: {trigger: 'axis', axisPointer: {type: 'shadow'}},
  xAxis: {type: 'category', data: DATA.goods.map(d => d.name),
          axisLabel: {rotate: 30, fontSize: 12}},
  yAxis: {type: 'value', name: '销售额(元)'},
  series: [{
    type: 'bar',
    data: DATA.goods.map(d => d.revenue),
    barMaxWidth: 42,
    itemStyle: {borderRadius: [6, 6, 0, 0],
      color: new echarts.graphic.LinearGradient(0, 0, 0, 1,
        [{offset: 0, color: '#6c8dff'}, {offset: 1, color: '#4f7cff'}])},
    label: {show: true, position: 'top', fontSize: 11}
  }]
});
// 监听窗口缩放，避免图表变形
window.addEventListener('resize', () =>
  [goodsChart, storeChart, actionChart, userChart].forEach(c => c.resize()));
```

#### 3. 生成并打开看板

```bash
python scripts/generate_dashboard.py
# dashboard -> .../dashboard/index.html
# kpi: {"revenue": 6581.21, "orders": 11, "users": 50, "goods": 11}

# Windows：用默认浏览器打开
start "" "C:\Users\Lenovo\data-pipeline\dashboard\index.html"
```

也可在浏览器地址栏输入：

```
file:///C:/Users/Lenovo/data-pipeline/dashboard/index.html
```

#### 4. 验证可视化结果

**实测 KPI（明细 70 条）**：

| 指标 | 数值 |
|------|------|
| 总销售额 | 6581.21 元 |
| 总订单数 | 11 |
| 活跃用户数 | 50 |
| 商品种类数 | 11 |

图表数据与结果表一致，例如「商品销售额 Top10」首位为 `230121`（1467.04 元），
与 `agg_goods_stats` 查询结果完全相同；「门店营收占比」中 `313020` 份额最大。

验证要点：

1. 打开页面后 4 个图表均正常渲染，无空白区域（说明 `echarts.min.js` 路径正确）。
2. KPI 数值与 `SELECT ... FROM agg_goods_stats/agg_store_stats` 的查询结果一致。
3. 重新跑一遍 Flink 分析并再次执行本脚本，页面数据同步更新（数据由结果表实时读取）。

### 图表口径说明

| 图表 | 数据来源 | 口径 |
|------|----------|------|
| 商品销售额 Top10 | agg_goods_stats.total_revenue | 按商品汇总购买金额，降序取前 10 |
| 门店营收占比 | agg_store_stats.total_revenue | 各门店营收占总营收比例 |
| 用户行为分布 | agg_user_action_stats 五类计数 | 汇总所有用户的 buy/pv/cart/fav/scan 次数 |
| 用户消费 Top5 | agg_user_action_stats.total_amount | 按用户累计消费金额降序取前 5 |
| KPI 总订单数 | agg_store_stats.total_orders | 门店维度的购买订单数之和（避免与商品维度重复计数） |

### 实验思考题

1. 为什么看板采用「离线 ECharts + 内嵌 JSON」的方式，而不是请求后端接口？
2. 总订单数为什么使用 `agg_store_stats` 汇总，而不是 `agg_goods_stats.total_sales`？
3. 如果要把看板做成实时刷新（例如每 10 秒更新），现有方案需要怎样改造？

---

## 实验总结

### 完整数据流架构

```
┌─────────────────┐
│  Python 脚本    │  生成模拟购物数据
│  (数据生成)     │
└────────┬────────┘
         ↓
┌─────────────────┐
│    Kafka        │  消息队列缓冲
│  (容器)         │
└────────┬────────┘
         ↓
┌─────────────────┐
│    Flume        │  数据采集与传输
│  (Kafka→JdbcSink)│
└────────┬────────┘
         ↓
┌─────────────────┐
│    MySQL        │  数据持久化存储
│  (容器)         │
└────────┬────────┘
         ↓
┌─────────────────┐
│    Flink        │  流式实时分析
│  (容器)         │
└────────┬────────┘
         ↓
┌─────────────────┐
│    MySQL        │  结果存储
│  (容器)         │
└────────┬────────┘
         ↓
┌─────────────────┐
│  可视化看板     │  HTML + 本地 ECharts
│  (dashboard)    │  KPI + 4 类图表
└─────────────────┘
```

### Docker 服务清单

| 服务 | 容器名 | 端口 | 镜像 |
|------|--------|------|------|
| Zookeeper | zookeeper | 2181 | confluentinc/cp-zookeeper:7.4.0 |
| Kafka | kafka | 9092 | confluentinc/cp-kafka:7.4.0 |
| MySQL | mysql | 3306 | mysql:8.0 |
| Flink JobManager | jobmanager | 8081 | flink:1.18-scala_2.12 |
| Flink TaskManager | taskmanager | - | flink:1.18-scala_2.12 |

### 数据表清单

| 表名 | 类型 | 说明 |
|------|------|------|
| shopping_records | 原始表 | Flume(自研 JdbcSink) 写入的原始购物行为数据 |
| dim_users | 维度表 | 用户信息 |
| dim_products | 维度表 | 商品信息 |
| agg_user_action_stats | 结果表 | 用户行为统计 |
| agg_goods_stats | 结果表 | 商品销售统计 |
| agg_store_stats | 结果表 | 门店销售统计（批处理对照） |
| agg_goods_stream | 流式结果表 | 商品 10 秒窗口统计 |
| agg_store_stream | 流式结果表 | 门店 10 秒窗口统计 |
| agg_user_stream | 流式结果表 | 用户 10 秒窗口行为统计 |

### 可视化产物清单

| 文件 | 说明 |
|------|------|
| `dashboard/echarts.min.js` | 本地图表库（约 1MB，离线可用） |
| `dashboard/index.html` | 数据看板（数据内嵌，双击即可打开） |
| `scripts/generate_dashboard.py` | 从结果表取数并生成看板 |

### 实验报告要求

1. **实验环境**：记录 Docker 版本、容器状态截图
2. **实验步骤**：截图记录关键步骤的输出结果
3. **数据分析**：从 MySQL 中查询统计结果并进行分析
4. **实时性验证**：提供两次采样对比（窗口时间/行数持续推进）
5. **可视化结果**：附看板截图，并对照 KPI 说明业务结论
6. **问题与解决**：记录实验过程中遇到的问题及解决方案
7. **思考题回答**：回答各任务中的思考题

---

## 附录

### A. 常用 Docker 命令

```bash
# 查看所有容器状态
docker compose ps

# 查看服务日志
docker compose logs -f [service-name]

# 重启服务
docker compose restart [service-name]

# 进入容器
docker exec -it [container-name] bash

# 停止所有服务
docker compose down

# 停止并删除数据卷
docker compose down -v
```

### B. 一键启动脚本

创建文件 `start-all.sh`：

```bash
#!/bin/bash

echo "启动所有服务..."
docker compose up -d

echo "等待服务启动..."
sleep 10

echo "创建 Kafka Topics..."
docker exec -it kafka kafka-topics --create \
    --bootstrap-server localhost:9092 \
    --topic shopping-data \
    --partitions 3 \
    --replication-factor 1

echo "服务启动完成！"
echo ""
echo "服务状态："
docker compose ps
echo ""
echo "Flink Web UI: http://localhost:8081"
```

```bash
chmod +x start-all.sh
./start-all.sh
```

### C. 监控命令

```bash
# Kafka 监控
docker exec -it kafka kafka-topics --list --bootstrap-server localhost:9092
docker exec -it kafka kafka-consumer-groups --list --bootstrap-server localhost:9092

# Flume 监控
docker logs flume

# Flink 监控
docker compose logs jobmanager
curl http://localhost:8081/jobs/overview

# MySQL 监控
docker exec -it mysql mysql -u flink_user -pflink_password -e "SHOW PROCESSLIST;"

# 看板刷新（结果表更新后重新生成并打开）
python scripts/generate_dashboard.py
start "" "C:\Users\Lenovo\data-pipeline\dashboard\index.html"
```

### D. 故障排查（本次实验实际踩坑记录）

| 问题现象 | 原因 | 解决方案 |
|----------|------|----------|
| Kafka 启动即退出，日志 `Each listener must have a different port` | 两个 listener 都监听 9092 | 分开端口：`INTERNAL://0.0.0.0:9093,EXTERNAL://0.0.0.0:9092` |
| 宿主机 Python 报 `DNS Resolution failure` | 客户端连 9092 后拿到容器地址 `kafka:9092`，Windows 无法解析 | 使用双 listener，EXTERNAL 的 advertised 设为 `localhost:9092` |
| 宿主机访问 `172.24.0.x` 超时 | Docker Desktop(WSL2) 容器 IP 在 Windows 宿主机不可路由 | 只用端口映射 `localhost:9092 / 3306` 访问 |
| `kafka-python` 2.0.2 报 `No module named 'kafka.vendor.six.moves'` | 该版本不兼容 Python 3.12 | 安装 `kafka-python==2.1.5` |
| Flume 容器反复退出，日志 `Flume config file not mounted in /opt/flume-config` | 镜像启动脚本固定读取该目录，且需 `FLUME_AGENT_NAME` | 挂载到 `/opt-flume-config` 并设置 `FLUME_AGENT_NAME=agent` |
| Flume 报 `ClassNotFoundException: org.apache.flume.sink.jdbc.JdbcSink` | 官方发行版不含 JDBC Sink | 自研 Sink 编译打包后挂载到 `/opt/flume/lib`（见任务三） |
| Flume 日志只有 log4j WARN | 容器未挂载 log4j.properties | 挂载 `config/log4j.properties` 到 `/opt-flume-config` |
| Flink SQL `doesn't support consuming update changes` | 文件 sink 不支持流式聚合的更新流 | SQL 首行加 `SET 'execution.runtime-mode' = 'batch';` |
| Flink SQL `java.net.ConnectException: Connection refused` | sql-client 默认尝试连接远端集群 | 加 `SET 'execution.target' = 'local';` |
| `docker exec -it` 报 `cannot attach stdin to a TTY-enabled container` | 非交互终端使用了 `-it` | 去掉 `-it`，改用 `docker exec kafka ...` |
| 镜像拉取失败 | 网络受限 | 配置 SOCKS5 代理 `127.0.0.1:1080` 或国内镜像加速器 |
| 看板图表空白 | `echarts.min.js` 未与 `index.html` 同目录，或文件下载不完整 | 重新下载并确认约 1MB；保持两者同目录 |
| 看板数据未更新 | 只重新打开了旧 HTML | 先执行 `python scripts/generate_dashboard.py` 再刷新页面 |

---

**实验完成**：按照上述步骤完成后，您将拥有一个完整的 Docker 容器化数据处理流水线
（Python 生成 → Kafka → Python 采集 → MySQL → Flink SQL 分析 → MySQL 结果表 → HTML 可视化看板）。