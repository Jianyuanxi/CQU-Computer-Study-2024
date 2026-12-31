# Hadoop 本地实验（Docker 伪分布式）

按 `01 课程资料\Hadoop实验指南.md` 在本机 Docker 里搭建 Hadoop 3.3.6 伪分布式环境，不需要华为云服务器。在指南的基础上扩展了 HDFS 全套命令、课程数据集、Combiner 对比、WebHDFS API 和作业管理。

## 目录

```
00 Hadoop本地实验（Docker）\
├─ README.md                 本文件
├─ 实验报告.docx              交给老师的报告（含截图和结果分析）
├─ hadoop-docker\            环境与代码
│  ├─ Dockerfile             Ubuntu 22.04 + JDK 8 + Hadoop 3.3.6（镜像回退下载 + SHA-512 校验）
│  ├─ docker-compose.yml     端口只绑定 127.0.0.1，HDFS 数据存在命名卷里
│  ├─ hadoop.ps1             管理脚本
│  ├─ shot.py / make_report.py  重新截图 / 重新生成实验报告
│  ├─ config\                core/hdfs/mapred/yarn-site.xml、hadoop-env.sh
│  ├─ scripts\entrypoint.sh  容器启动：格式化(仅首次) → HDFS → YARN → JobHistory → Web UI
│  └─ shared\                挂载到容器 /shared
│     ├─ mapper.py / reducer.py   Streaming 版 WordCount（支持 WC_SEP 自定义分隔符）
│     ├─ data\                    test.txt、课程实验一/二的数据
│     ├─ case-ecommerce\          进阶案例：数据生成、Java 作业链源码、独立校验
│     ├─ hue-web\app.py           Flask 管理台（端口 8090）
│     └─ jobs\                    9 个实验脚本 + run_all.sh
├─ 结果\                     每个实验的完整终端输出（00 为镜像构建日志）
└─ 截图\                     各 Web UI 页面截图
```

## 运行

前提：Docker Desktop 已启动。在 `hadoop-docker` 目录的 PowerShell 里：

```powershell
.\hadoop.ps1 up        # 构建镜像并启动（首次约 10 分钟，主要是下载）
.\hadoop.ps1 status    # 看容器、jps 进程、各 Web UI 状态码
.\hadoop.ps1 test      # 跑全部 9 个实验（约 12 分钟），输出写到 shared\results\
.\hadoop.ps1 shell     # 进容器手动敲命令
.\hadoop.ps1 down      # 停止（HDFS 数据保留）
.\hadoop.ps1 reset     # 停止并清空 HDFS 数据
```

单独跑某个实验：`docker exec hadoop bash /shared/jobs/03_wordcount_jar.sh`

## Web 界面

| 地址 | 内容 |
|---|---|
| http://localhost:9870 | HDFS NameNode：DataNode、块、文件浏览 |
| http://localhost:8088 | YARN ResourceManager：作业、节点、队列 |
| http://localhost:19888 | JobHistory：已完成 MapReduce 作业的计数器和日志 |
| http://localhost:8042 | NodeManager |
| http://localhost:9864 | DataNode（9870 页面里上传/下载文件时会跳到这里） |
| http://localhost:8090 | 自制管理台：HDFS 浏览/上传/下载/删除、提交作业、查看与终止作业 |

## 实验清单

| 编号 | 脚本 | 内容 | 对应 |
|---|---|---|---|
| 01 | 01_cluster_status.sh | jps、dfsadmin -report、YARN 节点、端口 | 指南第 4 步 |
| 02 | 02_hdfs_ops.sh | HDFS 增删改查、getmerge、setrep、fsck | 指南第 5 步，课程实验一 |
| 03 | 03_wordcount_jar.sh | 自带 jar 跑 WordCount（指南数据 + 课程数据） | 指南第 6 步方式一，课程实验二 |
| 04 | 04_streaming.sh | Python Streaming WordCount，与 jar 结果 diff；逗号分隔统计人名 | 指南第 6 步方式二 |
| 05 | 05_combiner_bigdata.sh | 300 MB 语料，3 个块 → 3 个 Map，对比有无 Combiner | 扩展 |
| 06 | 06_pi_and_examples.sh | pi 估算、grep 正则统计 | 扩展 |
| 07 | 07_webhdfs_api.py | 用 WebHDFS REST API 读写 HDFS | 扩展，综合实验一 Python API |
| 08 | 08_job_mgmt.sh | yarn application 列表/状态/日志/kill | 指南第 7 步 |
| 09 | 09_ecommerce_case.sh | **进阶案例**：500 万订单，三段 Java 作业链求每省销售额 Top-3 品类，单机独立复算核对 | 替代指南里过于简单的 WordCount |

### 进阶案例（09）用到的技术

源码在 `hadoop-docker\shared\case-ecommerce\`：`gen_data.py` 生成带脏数据的订单/用户/商品，`src\ecom\*.java` 是作业链，`verify.py` 不经 MapReduce 独立重算并逐行比对。

| 作业 | 技术点 |
|---|---|
| 1 清洗 + Join | 分布式缓存做 Map 端 Join（商品小表）、MultipleInputs 做 Reduce 端 Join（用户表）、自定义计数器统计 6 类数据质量 |
| 2 聚合 | 自定义 Writable 同时传金额和订单数、Combiner、金额用“分”存 long 避免浮点误差 |
| 3 Top-N | 组合键 + 自定义 Partitioner + 分组比较器（二次排序），Reducer 只取前 N 个 |

单独运行：`docker exec hadoop bash /shared/jobs/09_ecommerce_case.sh`，改 Top-N：`TOPN=5` 环境变量。

## 和指南相比的改动

- 端口只映射到 `127.0.0.1`，局域网里的其他机器访问不到（指南映射到 0.0.0.0，HDFS 未开权限校验时等于对外敞开）。
- Flask 在构建镜像时装好，不在每次启动时联网 `pip install`。
- Hadoop 安装包依次尝试华为云、清华、Apache 归档三个源，并对照官方 SHA-512 校验。
- 启动前清理旧 pid 文件，容器重启后守护进程不会因“已在运行”而拒绝启动。
- DataNode 以 `localhost` 注册并映射 9864，宿主机上用 9870 网页或 WebHDFS 上传下载文件不会因解析不了容器主机名而失败。
- 开启 YARN 日志聚合，`yarn logs` 和 JobHistory 能看到每个任务的日志。
- reducer.py 改为流式累加，不把全部数据读进内存，可以兼作 Combiner。
- Web 管理台调用命令全部用参数列表，不拼 shell 字符串。
