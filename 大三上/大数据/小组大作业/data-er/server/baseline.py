"""对比实验的两个对照组。只读线上，修复效果在影子表里对标准答案打分，不改线上。

规则组：按报警信号查表判断根因，不会修。
日志组：把报警、作业状态、异常堆栈、发布记录、当前 SQL 一次性给大模型，不给工具、不看样本、不验证，方案直接采用。
"""
import json
import re
import time

from . import config, db, flink, verify
from .agent import ROOTS, new_meter

RULE = [("job", "poison"), ("dup", "dup"), ("null_price", "rename"), ("null_", "null"), ("bad_", "format"),
        ("late", "tz"), ("log_price", "unit"), ("volume", "surge"), ("ledger", "drop")]

PROMPT = """你是数据工程师。下面是一条 Flink SQL 流水线的报警和日志，请判断根因并给出修复。
流水线：Kafka 主题 orders（JSON，字段全是 STRING：event_id, invoice, stock_code, description, quantity, price, customer_id, country, order_ts, app_ver，另有 kts BIGINT 毫秒）→ 清洗 SQL → MySQL。
清洗 SQL 是一条 SELECT，只能 FROM src，输出 11 列：event_id, invoice, stock_code, quantity, price, customer_id, country, order_ts, kts, app_ver, bad_reason（不为 NULL 的进隔离区）。上游新增的字段写进 extra_cols。
只输出一个 JSON：{"root_cause": 下列之一 %s, "type": "patch"|"backfill"|"no_action", "clean_sql": "...", "extra_cols": []}
其中 unit 单位/倍数错；rename 字段改名；dup 重复；tz 时间偏移；format 格式变化；null 字段丢失；drop 数据没发来；poison 脏值导致作业崩溃；surge 真实业务波动。""" % ROOTS


def rule(inc):
    keys = [s["key"] for s in inc["signals"]]
    for k, r in RULE:
        if any(x.startswith(k) for x in keys):
            return r
    return "other"


def run(sysm, inc):
    out = {"rule": dict(root=rule(inc), fixed=None)}
    if sysm.agent.llm.mode != "live":
        return out
    meter, t = new_meter(), time.time()
    ctx = {"报警": [s["name"] + "：" + s["detail"] for s in inc["signals"]], "作业状态": flink.state(sysm.job),
           "异常": flink.exceptions(sysm.job) or "无", "发布记录": db.q("SELECT * FROM upstream_changes ORDER BY ts DESC LIMIT 5"), "当前清洗SQL": sysm.clean_sql}
    m = sysm.agent.llm.chat([{"role": "system", "content": PROMPT}, {"role": "user", "content": json.dumps(ctx, ensure_ascii=False, default=str)}], None, meter)
    r = dict(sec=round(time.time() - t, 1), meter=meter, raw=m["content"][:3000])
    out["log"] = r
    try:
        j = json.loads(re.search(r"\{.*\}", m["content"], re.S).group(0))
    except (AttributeError, ValueError):
        r["error"] = "输出不是 JSON"
        return out
    r.update(root=j.get("root_cause"), type=j.get("type"))
    if r["type"] == "patch":
        try:
            extra = [str(c).lower() for c in j.get("extra_cols") or []]
            sql = flink.validate_patch(j.get("clean_sql") or "", extra)
            n = sysm.next_run()
            res = verify.shadow(n, sql, extra, inc["t0"], inc["fault_win"])
            t1 = int(time.time() * 1000) - 20_000
            t1 = min(res["t1"], t1 - t1 % config.BUCKET)
            r.update(score=sysm.rep.score(inc["fault_win"], t1, f"sh{n}_"), checks_failed=[c["name"] for c in res["checks"] if not c["ok"]])
        except flink.SqlError as e:
            r["error"] = str(e)[:300]
    return out
