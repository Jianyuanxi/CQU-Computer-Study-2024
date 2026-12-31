# 数据急诊室：先验证、后上线的实时数仓自愈 Agent

Kafka、Flink、MySQL 都在本机 Docker 里，网页和 Agent 用 Python，大模型用 DeepSeek 接口。

## 第一次安装

1. 装 Docker Desktop 和 Python 3.11 以上，打开 Docker Desktop。
2. 在本目录执行 `pip install -r requirements.txt`。
3. 数据：`data/events.parquet` 和 `data/sku_profile.csv` 已经处理好就跳过。否则从 UCI 下载 Online Retail II 的压缩包放到 `data/online_retail_ii.zip`，执行 `python data/prepare.py`。
   来源：https://archive.ics.uci.edu/dataset/502/online+retail+ii
4. `flink/lib/` 里要有 3 个 jar：`flink-sql-connector-kafka-3.4.0-1.20`、`flink-connector-jdbc-3.4.0-1.20`、`mysql-connector-j-8.4.0`。都在 Maven 中央仓库。
5. 启动后点网页左上角的大模型名字，填 API key，点“测试并保存”。key 存在本机的 `config.toml`，以后不用再填。也可以把 `config.example.toml` 复制成 `config.toml` 手动填。

## 启动

执行 `.\start.ps1`，浏览器会打开 http://127.0.0.1:8600 ，点右上角“启动流水线”，约 1 分钟后状态变成“正常”。

花费按 DeepSeek 官方规则算：每次调用用接口返回的真实用量，分缓存命中、未命中、输出三档单价，工作日 9–12 点和 14–18 点按 2 倍。

关闭：网页点“停止”，窗口按 Ctrl+C，再执行 `docker compose stop`。

没有密钥也能看整条流程：先执行 `$env:DATA_ER_FAKE_LLM=1` 再启动。这时方案来自写好的脚本，页面顶部显示“脚本模式”。

## 演示步骤

1. 启动，等状态“正常”。
2. 点“金额单位元变分”。曲线会冲高，10 到 15 秒报警。
3. 切到“与普通问数助手对照”，两边同时问销售额。
4. 点“跳过验证直接上线”，程序拒绝，“审计”里有记录。
5. 看排查过程、影子对比、改了什么。
6. 点“批准上线”，看曲线回到标准答案，诊断书下方出现逐行正确率。
7. 点“上游恢复正常”。再点“真实大促”，看 Agent 判断不修。
8. 时间够就切到“难题”，点“灰度改单位”：只有三成消息改成分，看 Agent 按版本号区分。
9. 打开“对比实验”，讲三组差距。
10. 请老师在“自己出题”里随便配一个故障。比例选“全部”最稳；“数量乘整数、一半”这类原值无法还原，线上会和标准答案差约两成，可以拿来讲边界。

投影时按 Ctrl 和加号放大到 110%。

## 目录

| 位置 | 内容 |
|---|---|
| `server/replayer.py` | 上游模拟器：重放真实订单、注入故障、保存标准答案 |
| `server/flink.py` | 拼 Flink SQL、提交作业、限制 Agent 能改的范围 |
| `server/agent.py` | Agent 的提示词、工具、循环 |
| `server/verify.py` | 影子作业和检查项 |
| `server/core.py` | 异常检测、事故流程、审批、执行、复查、回滚 |
| `server/baseline.py` | 对比实验的两个对照组 |
| `web/` | 网页 |
| `tests/smoke_pipeline.py` | 流水线冒烟测试 |
| `server/evalres.py` | 汇总对比实验结果，供网页“对比实验”显示 |
| `tests/test_cost.py` | 计费规则的单元测试 |
| `tests/e2e.py` | 端到端测试，默认跑九个常见场景；难题写名字 `python tests/e2e.py gray rename2 euro sec trap mix --compare` |

## 用到的开源软件

Apache Kafka 3.9.1、Apache Flink 1.20.5、MySQL 8.4、FastAPI、ECharts 5.6.0、jsdiff 7.0.0。
数据集：Chen, D. (2012). Online Retail II. UCI Machine Learning Repository. CC BY 4.0.
