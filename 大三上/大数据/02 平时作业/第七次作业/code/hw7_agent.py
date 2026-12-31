"""第七次作业：基于官方 quickstart 改写的商品评论实时分析 Agent 与作业定义。

与官方示例的差异：
1. Ollama 跑在 Windows 主机上，容器内经 host.docker.internal 访问；
2. 模型换成本机已有的 qwen3-vl:8b；
3. 输入只取前 20 条评论（reviews_20.txt），便于本地 8B 模型在几分钟内跑完；
4. 解析模型输出前先截取 {...} 片段，并校验 score 范围，解析失败时输出 score=-1 而不是让作业失败。
"""
import json
import re
from pathlib import Path
from typing import cast

from pyflink.common import WatermarkStrategy
from pyflink.datastream import StreamExecutionEnvironment
from pyflink.datastream.connectors.file_system import FileSource, StreamFormat

from flink_agents.api.agents.agent import Agent
from flink_agents.api.chat_message import ChatMessage
from flink_agents.api.core_options import AgentExecutionOptions
from flink_agents.api.decorators import action, chat_model_setup, prompt, tool
from flink_agents.api.events.chat_event import ChatRequestEvent, ChatResponseEvent
from flink_agents.api.events.event import Event, InputEvent, OutputEvent
from flink_agents.api.events.event_type import EventType
from flink_agents.api.execution_environment import AgentsExecutionEnvironment
from flink_agents.api.prompts.prompt import Prompt
from flink_agents.api.resource import ResourceDescriptor, ResourceName, ResourceType
from flink_agents.api.runner_context import RunnerContext
from flink_agents.examples.quickstart.agents.custom_types_and_resources import (
    ProductReview,
    ProductReviewAnalysisRes,
    notify_shipping_manager,
    review_analysis_prompt,
)

HERE = Path(__file__).parent
OLLAMA_URL = "http://host.docker.internal:11434"
MODEL = "qwen3-vl:8b"


def parse_result(text: str) -> tuple[int, list[str]]:
    """从模型回复中取出 JSON；格式不对时返回 (-1, [原因])。"""
    m = re.search(r"\{.*\}", text, re.S)
    if not m:
        return -1, ["无法解析: 回复中没有 JSON"]
    try:
        obj = json.loads(m.group(0))
        score = int(obj["score"])
        reasons = [str(r) for r in obj.get("reasons", [])]
    except (ValueError, KeyError, TypeError) as e:
        return -1, [f"无法解析: {type(e).__name__}"]
    if not 1 <= score <= 5:
        return -1, [f"score 越界: {score}"]
    return score, reasons


class ReviewAnalysisAgent(Agent):
    """读一条商品评论，给出 1~5 分满意度和不满意原因。"""

    @prompt
    @staticmethod
    def review_analysis_prompt() -> Prompt:
        return review_analysis_prompt

    @tool
    @staticmethod
    def notify_shipping_manager(id: str, review: str) -> None:
        """Notify the shipping manager when product received a negative review due to
        shipping damage.

        Parameters
        ----------
        id : str
            The id of the product that received a negative review due to shipping damage
        review: str
            The negative review content
        """
        notify_shipping_manager(id=id, review=review)

    @chat_model_setup
    @staticmethod
    def review_analysis_model() -> ResourceDescriptor:
        return ResourceDescriptor(
            clazz=ResourceName.ChatModel.OLLAMA_SETUP,
            connection="ollama_server",
            model=MODEL,
            prompt="review_analysis_prompt",
            tools=["notify_shipping_manager"],
            extract_reasoning=True,
            # 本地 8B 思考模型在默认 2048 上下文里会无限思考，关闭思考并放大上下文；
            # keep_alive 默认 False 会让模型每次请求后卸载，改为常驻 10 分钟
            think=False,
            num_ctx=4096,
            keep_alive="10m",
        )

    @action(EventType.InputEvent)
    @staticmethod
    def process_input(event: Event, ctx: RunnerContext) -> None:
        review = ProductReview.model_validate(cast("InputEvent", event).input)
        ctx.short_term_memory.set("id", review.id)
        content = f'"id": {review.id},\n"review": {review.review}'
        ctx.send_event(ChatRequestEvent(
            model="review_analysis_model",
            messages=[ChatMessage.user("")],
            prompt_args={"input": content},
        ))

    @action(EventType.ChatResponseEvent)
    @staticmethod
    def process_chat_response(event: Event, ctx: RunnerContext) -> None:
        text = cast("ChatResponseEvent", event).response.text
        score, reasons = parse_result(text)
        ctx.send_event(OutputEvent(output=ProductReviewAnalysisRes(
            id=ctx.short_term_memory.get("id"), score=score, reasons=reasons)))


def main() -> None:
    env = StreamExecutionEnvironment.get_execution_environment()
    env.set_parallelism(1)
    agents_env = AgentsExecutionEnvironment.get_execution_environment(env)
    agents_env.get_config().set(AgentExecutionOptions.NUM_ASYNC_THREADS, 2)
    # 0.4 默认 max-retries=0：模型偶尔生成非法工具调用，Ollama 返回 500 就会让整个作业失败
    agents_env.get_config().set(AgentExecutionOptions.MAX_RETRIES, 3)
    agents_env.add_resource(
        "ollama_server",
        ResourceType.CHAT_MODEL_CONNECTION,
        ResourceDescriptor(clazz=ResourceName.ChatModel.OLLAMA_CONNECTION,
                           base_url=OLLAMA_URL, request_timeout=300),
    )
    reviews = env.from_source(
        source=FileSource.for_record_stream_format(
            StreamFormat.text_line_format(), f"file://{HERE}/reviews_20.txt").build(),
        watermark_strategy=WatermarkStrategy.no_watermarks(),
        source_name="product_review_source",
    ).map(lambda x: ProductReview.model_validate_json(x))

    result = (agents_env.from_datastream(input=reviews, key_selector=lambda x: x.id)
              .apply(ReviewAnalysisAgent())
              .to_datastream())
    result.print()
    agents_env.execute("HW7 Review Analysis Agent")


if __name__ == "__main__":
    main()
