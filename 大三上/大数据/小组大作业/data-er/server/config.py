"""集中配置。密钥只从 config.toml 或环境变量读，config.toml 不进源码交付包。"""
import json
import os
import tomllib
from datetime import datetime, timedelta, timezone
from urllib.parse import urlsplit

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
_path = os.environ.get("DATA_ER_CONFIG") or os.path.join(ROOT, "config.toml")
_cfg = tomllib.load(open(_path, "rb")) if os.path.exists(_path) else {}
_llm = _cfg.get("llm", {})

LLM_KEY = os.environ.get("DATA_ER_LLM_KEY") or _llm.get("api_key", "")
LLM_BASE = _llm.get("base_url", "https://api.deepseek.com")
LLM_MODEL = _llm.get("model", "deepseek-flash")
# 单价：元 / 百万 token，填空闲时段的价。DeepSeek 官方价目：https://api-docs.deepseek.com/zh-cn/quick_start/pricing
PRICE_HIT = float(_llm.get("price_hit", 0.02))  # 输入，缓存命中
PRICE_IN = float(_llm.get("price_in", 1.0))     # 输入，缓存未命中
PRICE_OUT = float(_llm.get("price_out", 4.0))   # 输出
# 工作日里的法定节假日全天按空闲价。只列到 2027 元旦，之后要按国务院当年的放假通知补
HOLIDAYS = {"2027-01-01"}
CST = timezone(timedelta(hours=8))
FAKE_LLM = os.environ.get("DATA_ER_FAKE_LLM") == "1"   # 仅测试管道用，页面会明示“脚本模式”

# 网页跑在本机用默认值；跑在容器里由 compose 传服务名
KAFKA = os.environ.get("DATA_ER_KAFKA", "127.0.0.1:9094")
TOPIC = "orders"
FLINK = os.environ.get("DATA_ER_FLINK", "http://127.0.0.1:8081")
GATEWAY = os.environ.get("DATA_ER_GATEWAY", "http://127.0.0.1:8083")
DB = dict(host=os.environ.get("DATA_ER_DB_HOST", "127.0.0.1"), port=int(os.environ.get("DATA_ER_DB_PORT", 3307)), database="er", charset="utf8mb4")
RATE = int(_cfg.get("replay", {}).get("rate", 120))    # 条/秒
BUCKET = 10_000                                         # 毫秒，所有统计桶
MAX_DATA_ROWS = 5000                                    # 单次数据修改行数上限


def is_peak(ts):
    """DeepSeek 高峰时段：北京时间周一至周五（不含法定节假日）9–12 点、14–18 点，价格是空闲时段的 2 倍。"""
    d = datetime.fromtimestamp(ts, CST)
    return d.weekday() < 5 and d.strftime("%Y-%m-%d") not in HOLIDAYS and (9 <= d.hour < 12 or 14 <= d.hour < 18)


def llm_cost(hit, miss, out, ts):
    """一次调用的花费（元）。只有 DeepSeek 官方接口才按高峰翻倍，别家按填的单价算。"""
    k = 2 if urlsplit(LLM_BASE).hostname == "api.deepseek.com" and is_peak(ts) else 1
    return (hit * PRICE_HIT + miss * PRICE_IN + out * PRICE_OUT) * k / 1e6


def save_llm(key, base, model, price_in, price_out, price_hit):
    """网页上填的大模型配置写进 config.toml 并立即生效。先写临时文件再替换，写一半断电也不会丢旧配置。"""
    global LLM_KEY, LLM_BASE, LLM_MODEL, PRICE_IN, PRICE_OUT, PRICE_HIT
    q = lambda s: json.dumps(s, ensure_ascii=False)     # JSON 字符串的转义和 TOML 基本字符串一致
    text = ("# 由网页保存。这个文件不要发给别人，也不要打进源码包。\n[llm]\n"
            f"api_key = {q(key)}\nbase_url = {q(base)}\nmodel = {q(model)}\n"
            "# 单价：元 / 百万 token，填空闲时段的价，只用于页面上算花费\n"
            f"price_hit = {float(price_hit)}    # 输入，缓存命中\n"
            f"price_in = {float(price_in)}      # 输入，缓存未命中\n"
            f"price_out = {float(price_out)}     # 输出\n\n[replay]\nrate = {RATE}\n")
    tomllib.loads(text)
    with open(_path + ".tmp", "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(_path + ".tmp", _path)
    LLM_KEY, LLM_BASE, LLM_MODEL = key, base, model
    PRICE_IN, PRICE_OUT, PRICE_HIT = float(price_in), float(price_out), float(price_hit)
