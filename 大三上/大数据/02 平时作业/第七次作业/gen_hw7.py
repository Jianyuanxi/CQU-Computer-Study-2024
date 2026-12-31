"""生成第七次作业：Apache Flink Agents 使用体验报告。结果数据读自 code/results.json。"""
import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT.parent / "tools"))
from hwdoc import Writer, new_doc  # noqa: E402

IMG = ROOT / "截图"
OUT = ROOT / "20241212-简沅晞-第七次作业.docx"
R = json.loads((ROOT / "code" / "results.json").read_text(encoding="utf-8"))

d = new_doc(str(OUT))
w = Writer(d)
_fig = w.figure
w.figure = lambda path, cap, width_cm=None: _fig(str(IMG / path), cap, width_cm=width_cm)

w.title("Apache Flink Agents 使用体验报告")

w.h1("引言")
w.p("目前常见的 AI Agent 框架（如 LangChain、LangGraph）大多面向“用户提问—模型回答”的交互场景，"
    "由人的请求触发，一问一答。而在实时风控、智能运维、舆情监测等大数据场景中，触发 Agent 的是源源不断的系统事件，"
    "要求 Agent 7×24 小时持续运行，并具备分布式扩展、状态管理和故障恢复能力，这些恰好是流处理引擎 Flink 的长项。")
w.p("Apache Flink Agents 是 Flink 社区推出的事件驱动 Agent 框架，把 Agent 做成 Flink 作业中的一个算子。"
    "本文在 Docker 容器中搭建 Flink 1.20.5 单机集群，安装 Flink Agents 0.4.0，"
    "以官方商品评论分析示例为基础改写作业，接入本机 Ollama 运行的 qwen3-vl:8b 模型，"
    "让 Agent 从评论流中逐条给出满意度评分和不满意原因；记录搭建过程中遇到的问题和解决方法，"
    "并对运行结果做人工核对，最后总结使用体会。")

w.h1("一、Flink Agents 简介")
w.p("Flink Agents 的核心思路是：不为流式 Agent 另造运行时，而是让 Agent 成为 Flink 管道里的一等算子，"
    "直接继承 Flink 的流式消费、分布式调度、状态管理与 Checkpoint 容错能力[1]。"
    "上游数据进入算子后被包装为输入事件（InputEvent），事件触发对应的动作（Action），"
    "动作中可以发出新事件（如请求大模型的 ChatRequestEvent），最终以输出事件（OutputEvent）交给下游算子。")
w.table("Flink Agents 核心概念", ["概念", "作用", "本次实验中的对应"], [
    ["Agent", "声明提示词、模型、工具和一组 Action 的业务单元", "ReviewAnalysisAgent"],
    ["Event", "在 Agent 内部流转的消息，驱动处理向前推进", "InputEvent、ChatRequestEvent、ChatResponseEvent、OutputEvent"],
    ["Action", "绑定某类事件的处理函数，可再发出新事件", "process_input、process_chat_response"],
    ["Resource", "模型连接、工具、提示词等可复用组件，按名字注册和引用", "ollama_server 连接、review_analysis_model、notify_shipping_manager 工具"],
    ["Memory", "基于 Flink State 的短期记忆，随 Checkpoint 持久化", "按评论 id 暂存，输出时取回"],
], [2.2, 6.0, 6.0])
w.p("框架提供两种编程方式：Workflow Agent 由开发者用事件和 Action 显式编排流程，路径固定、便于测试；"
    "ReAct Agent 由大模型自主决定推理与调用工具的循环，适合流程不确定的任务。本次实验使用 Workflow 方式。")

w.h1("二、实验环境")
w.table("实验环境", ["项目", "版本 / 配置"], [
    ["运行方式", "Docker Desktop 容器（镜像 flink:1.20.5-java17，Ubuntu 22.04）"],
    ["Java / Flink", "OpenJDK 17.0.21，Flink 1.20.5 单机集群（1 个 TaskManager，2 个任务槽）"],
    ["Python", "3.10.12，独立虚拟环境 /opt/venv"],
    ["Python 包", "flink-agents 0.4.0、apache-flink 1.20.5、pemja 0.5.7、ollama 0.6.1"],
    ["模型服务", "Windows 主机上的 Ollama 0.40.10，模型 qwen3-vl:8b（Q4_K_M 量化，全部载入显存）"],
    ["输入数据", "官方示例 product_review.txt 的前 20 条商品评论"],
], [3.0, 11.2])
w.figure("01-环境核验.png", "容器内的环境核验", width_cm=10.5)
w.p("图 1 依次确认了操作系统与 Java 版本、Flink 版本、虚拟环境中的 Python 包、lib 目录中的 flink-python jar、"
    "Flink 配置中指定的 Python 解释器，以及容器经 host.docker.internal 能访问主机上的 Ollama 并列出模型。")

w.h1("三、搭建与运行过程")
w.h2("1. 安装 Flink Agents")
w.p("按官方安装文档[2]，PyFlink 作业需要把 flink-python jar 复制到 Flink 的 lib 目录，"
    "并在虚拟环境中安装与 Flink 版本一致的 apache-flink 和 flink-agents。Flink Agents 的 Java 分发包"
    "由框架通过 pipeline.jars 自动注册，Python 作业无需手动复制。")
w.code("""
apt-get install -y python3 python3-pip python3-venv
python3 -m venv /opt/venv
/opt/venv/bin/pip install flink-agents==0.4.0 apache-flink==1.20.5
cp /opt/flink/opt/flink-python-1.20.5.jar /opt/flink/lib/
# config.yaml 中指定 Python worker 使用虚拟环境
python.executable: /opt/venv/bin/python
python.client.executable: /opt/venv/bin/python
""")
w.h2("2. 改写官方示例")
w.p("官方 quickstart 的商品评论示例读取评论文件，由 Agent 调用大模型给出 1～5 分满意度和不满意原因；"
    "当评论涉及运输损坏时，模型还可以调用 notify_shipping_manager 工具通知物流负责人。"
    "结合本机条件，对示例做了四处改动：")
w.bullet("Ollama 运行在 Windows 主机上，连接地址由默认的 localhost 改为 http://host.docker.internal:11434；")
w.bullet("模型由示例中的 qwen3:8b 改为本机已有的 qwen3-vl:8b，省去约 5 GB 的下载；")
w.bullet("输入只取前 20 条评论，并去掉持续监控目录的设置，使作业读完后自然结束；")
w.bullet("解析模型输出时先截取花括号内的 JSON，再校验 score 是否在 1～5 之间，"
         "解析失败时输出 score = -1 而不是让整个作业失败（官方示例直接 json.loads，格式不对就抛异常）。")
w.p("Agent 的核心是两个 Action：process_input 收到评论后把 id 写入短期记忆，并发出请求模型的事件；"
    "process_chat_response 收到模型回复后解析评分，发出输出事件。关键代码如下：")
w.code("""
@action(EventType.InputEvent)
@staticmethod
def process_input(event: Event, ctx: RunnerContext) -> None:
    review = ProductReview.model_validate(event.input)
    ctx.short_term_memory.set("id", review.id)
    content = f'"id": {review.id},\\n"review": {review.review}'
    ctx.send_event(ChatRequestEvent(model="review_analysis_model",
                                    messages=[ChatMessage.user("")],
                                    prompt_args={"input": content}))

@action(EventType.ChatResponseEvent)
@staticmethod
def process_chat_response(event: Event, ctx: RunnerContext) -> None:
    score, reasons = parse_result(event.response.text)
    ctx.send_event(OutputEvent(output=ProductReviewAnalysisRes(
        id=ctx.short_term_memory.get("id"), score=score, reasons=reasons)))
""")
w.p("主程序中，Agent 通过 from_datastream 挂到数据流上，key_selector 按商品 id 分区，"
    "同一商品的评论会落到同一份短期记忆中：")
w.code("""
agents_env = AgentsExecutionEnvironment.get_execution_environment(env)
agents_env.get_config().set(AgentExecutionOptions.NUM_ASYNC_THREADS, 2)
agents_env.get_config().set(AgentExecutionOptions.MAX_RETRIES, 3)
agents_env.add_resource("ollama_server", ResourceType.CHAT_MODEL_CONNECTION,
    ResourceDescriptor(clazz=ResourceName.ChatModel.OLLAMA_CONNECTION,
                       base_url=OLLAMA_URL, request_timeout=300))
result = (agents_env.from_datastream(input=reviews, key_selector=lambda x: x.id)
          .apply(ReviewAnalysisAgent())
          .to_datastream())
result.print()
""")
w.h2("3. 提交作业与排错")
w.p("启动集群后用 flink run -py 提交作业，前后共提交 5 次，前 4 次遇到的问题及处理见图 2。")
w.figure("02-排错过程.png", "前四次提交遇到的问题与处理", width_cm=12.5)
w.bullet("**TaskManager 找不到虚拟环境的包。**第一次提交作业立即失败，日志报 No module named 'pemja'。"
         "pemja 是 Flink 在 JVM 内嵌 Python 解释器的桥接库，TaskManager 进程启动时并不知道虚拟环境的位置。"
         "官方文档要求在启动集群前导出 PYTHONPATH 指向虚拟环境的 site-packages，照此重启集群后该错误消失。")
w.bullet("**Agent 类不能写在主脚本里。**第二次提交报 module '__main__' has no attribute 'ReviewAnalysisAgent'。"
         "原因是 Agent 在客户端被序列化成执行计划，TaskManager 的 Python worker 要按“模块名 + 类名”重新导入，"
         "而写在提交脚本里的类属于 __main__，worker 一侧无法导入。这也是官方示例把 Agent 单独放在 agents 目录的原因。"
         "把 Agent 移到 hw7_agent.py 模块，提交时用 -pyfs 一并分发后解决。")
w.bullet("**本地思考模型过慢。**第三次作业正常运行，但 5 分钟只输出 2 条结果。Ollama 日志显示上下文窗口只有 2048，"
         "qwen3 系列默认先输出大段思考再给答案。另外，Ollama Setup 的 keep_alive 默认值为 False，"
         "模型可能在每次请求后被卸载。为此在模型配置中设置 think=False、num_ctx=4096、keep_alive=\"10m\"。")
w.bullet("**一次模型错误让整个作业失败。**第四次作业输出 14 条结果后失败，日志报 ChatResponseError："
         "invalid character 'X' looking for beginning of value（status code: 500）。查 Ollama 日志发现是"
         "“qwen tool call parsing failed”：模型想调用工具，但生成的调用参数不是合法 JSON，Ollama 直接返回 500。"
         "Flink Agents 0.4 把 max-retries 的默认值定为 0，模型调用失败不会重试，异常一路抛到算子，导致整个作业失败。"
         "设置 AgentExecutionOptions.MAX_RETRIES = 3 后重新提交，作业顺利处理了 19 条评论，"
         "但仍有 1 条因工具调用循环失败，详见第四节。"
         "这说明在流式场景下，单条记录的模型错误必须被隔离，否则会拖垮整条管道。")
w.p(R["speed_note"])
w.h2("4. 运行监控")
w.p("作业运行时，在 Flink Web UI 中可以看到集群有 1 个 TaskManager、2 个任务槽（图 3）；"
    "作业拓扑由“文件源 → 反序列化 Map”和“ReviewAnalysisAgent → Map → Print”两个任务组成（图 4），"
    "Agent 与普通算子一样参与调度，可以查看其处理的记录数和背压情况。")
w.figure("03-WebUI概览.png", "Flink Web UI 集群概览", width_cm=11.0)
w.figure("04-作业运行拓扑.png", "评论分析作业的运行拓扑", width_cm=11.0)
w.p("除了 Print 输出，Flink Agents 0.4 还会写一份结构化的跟踪日志（trace-log），"
    "逐条记录每个事件的类型、所属评论、上游事件与产生它的 Action，可以把一条评论从输入到输出的完整链路串起来（图 5）。")
w.figure("05-跟踪日志.png", "Agent 跟踪日志中的事件统计与一条完整链路", width_cm=9.0)

w.h1("四、运行结果")
w.p(R["summary"])
w.figure("06-输出结果.png", "TaskManager 中打印的 19 条分析结果与工具通知", width_cm=12.5)
w.table("部分评论的分析结果与人工核对", ["评论（节选）", "模型评分", "模型给出的原因", "人工判断"],
        R["table"], [5.2, 1.8, 4.2, 3.0])
w.p(R["check"])
w.figure("07-作业异常页.png", "Web UI 中第五次作业的异常信息", width_cm=12.5)

w.h1("五、使用体会")
w.h2("1. 优点")
w.bullet("**Agent 与流处理天然融合**：评论从文件源流入、经 Agent 分析、再交给下游打印，"
         "整条链路是一个普通的 Flink 作业，可以在 Web UI 中监控，也可以直接换成 Kafka 源和数据库 Sink；")
w.bullet("**事件驱动、结构清晰**：业务逻辑被拆成“收到输入”和“收到模型回复”两个 Action，"
         "模型调用、工具调用由框架以事件形式完成，代码量很小；")
w.bullet("**可观测性好**：跟踪日志把每一步事件、上游关系和模型回复完整记下，排查“为什么这条结果不对”很方便；")
w.bullet("**本地模型即可运行**：通过 Ollama 连接本地模型，不需要 API 密钥和云端费用。")
w.h2("2. 不足")
w.bullet("**环境门槛高**：Flink、JDK、Python、PyFlink、flink-agents 的版本必须严格对应，"
         "PYTHONPATH、Python 解释器、Agent 类所在模块任何一处不对，作业都会在 TaskManager 中失败，"
         "而错误只出现在 TaskManager 日志里，提交端只显示“已提交”；")
w.bullet("**大模型延迟拖慢吞吐**：流处理算子通常是毫秒级，而本地 8B 模型每条评论需要十几秒到一分钟，"
         "大规模使用时必须控制并发、限流和超时，否则会造成上游背压；")
w.bullet("**模型输出不可靠**：小模型可能在 JSON 之外附带说明文字，也可能忽略关闭思考的参数，"
         "必须在 Action 中做格式校验和兜底，不能直接信任模型输出；")
w.bullet("**重试不等于只执行一次**：框架重试会重新执行工具调用，本次实验中同一条评论发出了 17 次重复通知；"
         "Flink 的 Checkpoint 只保证框架内部状态一致，外部动作的幂等要由业务自己保证；")
w.bullet("**仍处于预览阶段**：0.x 版本的 API 和默认配置变化较大（例如 0.4 移除了 from_list 本地执行方式），"
         "网上的旧示例常常跑不起来，用于核心业务需要锁定版本。")

w.h1("六、结论")
w.p("本次实验在 Docker 容器中完成了 Flink 1.20.5 与 Flink Agents 0.4.0 的部署，基于官方示例改写并成功运行了"
    "商品评论实时分析作业，Agent 调用本机 Ollama 模型对 20 条评论中的 19 条给出了正确的评分和原因，"
    "并在运输损坏评论上按设计调用了工具。过程中依次解决了 TaskManager 找不到虚拟环境、Agent 类无法在 worker 中导入、"
    "本地思考模型过慢、模型错误不重试四个问题；剩下的 1 条失败暴露了小模型工具调用循环和重试导致外部动作重复执行的风险。"
    "体验表明，Flink Agents 的价值不在于让 Agent 更聪明，而在于让 Agent 能像普通算子一样长期、稳定、可观测地运行在事件流上；"
    "代价是较高的环境搭建门槛，以及必须在业务代码中处理大模型的延迟与输出不确定性。"
    "对于需要持续处理事件流的场景，它是把大模型能力接入实时数据管道的一个很有前景的方案。")

w.h1("参考文献")
for r in [
    "[1] Apache Flink. Flink Agents 0.4 Documentation[EB/OL]. "
    "https://nightlies.apache.org/flink/flink-agents-docs-release-0.4/, 2026-12-02.",
    "[2] Apache Flink. Flink Agents Setup[EB/OL]. "
    "https://nightlies.apache.org/flink/flink-agents-docs-release-0.4/docs/get-started/setup/, 2026-12-02.",
    "[3] Apache Flink. Build Your First Agent[EB/OL]. https://nightlies.apache.org/flink/flink-agents-docs-release-0.4/"
    "docs/get-started/quickstart/create-agent/single-agent/, 2026-12-02.",
    "[4] Apache Software Foundation. apache/flink-agents（release-0.4 分支）[CP/OL]. "
    "https://github.com/apache/flink-agents, 2026-12-02.",
]:
    w.ref(r)

d.save(str(OUT))
print("saved", OUT)
