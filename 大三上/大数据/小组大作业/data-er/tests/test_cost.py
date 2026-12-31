"""计费规则测试：python tests/test_cost.py"""
import os
import sys
from datetime import datetime
from types import SimpleNamespace as NS

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from server import agent, config


def ts(s):
    return datetime.strptime(s, "%Y-%m-%d %H:%M:%S").replace(tzinfo=config.CST).timestamp()


for s, want in [("2026-11-30 08:59:59", 0), ("2026-11-30 09:00:00", 1), ("2026-11-30 11:59:59", 1), ("2026-11-30 12:00:00", 0),
                ("2026-11-30 14:00:00", 1), ("2026-11-30 17:59:59", 1), ("2026-11-30 18:00:00", 0),
                ("2026-12-06 10:00:00", 0), ("2027-01-01 10:00:00", 0)]:
    assert config.is_peak(ts(s)) == bool(want), s

config.LLM_BASE, config.PRICE_HIT, config.PRICE_IN, config.PRICE_OUT = "https://api.deepseek.com/v1", 0.02, 1.0, 4.0
idle, peak = ts("2026-12-06 10:00:00"), ts("2026-11-30 10:00:00")
near = lambda a, b: abs(a - b) < 1e-9
assert near(config.llm_cost(1e6, 0, 0, idle), 0.02) and near(config.llm_cost(0, 1e6, 0, idle), 1) and near(config.llm_cost(0, 0, 1e6, idle), 4)
assert near(config.llm_cost(1e6, 1e6, 1e6, peak), 10.04)
config.LLM_BASE = "https://api.deepseek.com.example.org"
assert near(config.llm_cost(0, 1e6, 0, peak), 1), "别家接口不翻倍"

# 接口返回 → 计量：有缓存字段、没有缓存字段各调一次
config.LLM_BASE = "https://api.deepseek.com"
agent.time = NS(time=lambda: idle)
uses = [NS(prompt_tokens=10000, completion_tokens=500, prompt_cache_hit_tokens=8000), NS(prompt_tokens=1000, completion_tokens=100)]
llm = agent.LLM.__new__(agent.LLM)
llm.fake = None
msg = NS(content="ok", tool_calls=None)
llm.cli = NS(chat=NS(completions=NS(create=lambda **k: NS(usage=uses.pop(0), choices=[NS(message=msg)]))))
m = agent.new_meter()
llm.chat([], None, m)
assert near(m["yuan"], 0.00416), m
llm.chat([], None, m)
assert near(m["yuan"], 0.00556) and m["hit"] == 8000 and m["in"] == 11000 and m["calls"] == 2, m
print("计费测试全部通过")
