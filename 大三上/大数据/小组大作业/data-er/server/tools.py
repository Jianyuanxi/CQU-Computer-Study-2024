"""给 Agent 的只读取证工具：看 Kafka 原始消息、对比前后样本。"""
import json
import math
import re
import statistics
import time
import uuid
from collections import Counter

from confluent_kafka import Consumer, TopicPartition

from . import config, db


def kafka_read(from_ms, n=300):
    c = Consumer({"bootstrap.servers": config.KAFKA, "group.id": f"er-peek-{uuid.uuid4().hex[:8]}", "enable.auto.commit": False})
    try:
        parts = [TopicPartition(config.TOPIC, p, int(from_ms)) for p in range(3)]
        offs = c.offsets_for_times(parts, timeout=10)
        offs = [o for o in offs if o.offset >= 0]
        if not offs:
            return []
        c.assign(offs)
        out, end = [], time.time() + 4
        while len(out) < n and time.time() < end:
            for m in c.consume(min(200, n - len(out)), 0.5):
                if not m.error():
                    out.append((m.timestamp()[1], m.value().decode("utf-8", "replace")))
        return out
    finally:
        c.close()


def _shape(v):
    return re.sub(r"[A-Za-z]+", "a", re.sub(r"\d+", "9", str(v)))[:18]


_prof = {}


def _ref():
    if not _prof:
        for r in db.q("SELECT stock_code, ref_price FROM sku_profile"):
            _prof[r["stock_code"]] = float(r["ref_price"])
    return _prof


def profile(msgs):
    ev, broken = [], 0
    for ts, raw in msgs:
        try:
            e = json.loads(raw)
            e["_lag_s"] = round((ts - float(e["order_ts"])) / 1000, 1) if isinstance(e.get("order_ts"), (int, float)) else None
            ev.append(e)
        except Exception:
            broken += 1
    n = len(ev)
    if not n:
        return {"消息数": 0}
    fields = Counter(k for e in ev for k in e if k != "_lag_s")
    res = {"消息数": n, "无法解析": broken, "不同event_id数": len({e.get("event_id") for e in ev}), "版本分布": dict(Counter(e.get("app_ver") for e in ev)), "字段": {}}
    for f in fields:
        if f in ("description", "invoice", "event_id", "app_ver"):
            continue
        vs = [e.get(f) for e in ev]
        nn = [v for v in vs if v not in (None, "")]
        d = {"出现率": round(fields[f] / n, 3), "空值率": round(1 - len(nn) / n, 3), "类型": dict(Counter(type(v).__name__ for v in nn))}
        num = [float(v) for v in nn if isinstance(v, (int, float))]
        if num and f != "order_ts":
            q = statistics.quantiles(num, n=20) if len(num) > 1 else num
            d["5%/50%/95%分位"] = [round(q[0], 2), round(statistics.median(num), 2), round(q[-1], 2)]
        if any(isinstance(v, str) for v in nn) and f in ("price", "quantity", "order_ts") or f not in config_base():
            d["样例"] = [str(v) for v in nn[:4]]
            d["格式"] = dict(Counter(_shape(v) for v in nn).most_common(3))
        res["字段"][f] = d
    ref = _ref()
    rat = [e["price"] / ref[e["stock_code"]] for e in ev if isinstance(e.get("price"), (int, float)) and e.get("stock_code") in ref and e["price"] > 0]
    if rat:
        res["单价/商品历史中位价"] = {"中位数": round(statistics.median(rat), 3), "超出0.1~10倍的占比": round(sum(r < .1 or r > 10 for r in rat) / len(rat), 4)}
    lag = [e["_lag_s"] for e in ev if e["_lag_s"] is not None]
    if lag:
        res["到达时间减下单时间(秒)中位数"] = statistics.median(lag)
    return res


def config_base():
    return {"stock_code", "quantity", "price", "customer_id", "country", "order_ts"}


def compare(before_ms, after_ms, n=600):
    a, b = kafka_read(before_ms, n), kafka_read(after_ms, n)
    out = {"故障前样本": profile(a), "故障后样本": profile(b)}
    vers = Counter()
    for _, raw in b:
        try:
            vers[json.loads(raw).get("app_ver")] += 1
        except Exception:
            pass
    out["故障后原始消息示例"] = [raw for _, raw in b[:2]]
    return out


def ts_text(ms):
    return time.strftime("%H:%M:%S", time.gmtime(ms / 1000 + 28800))      # 固定北京时间，不随电脑时区变


def compact(rows):
    out = []
    for r in rows:
        out.append({k: (round(v, 4) if isinstance(v, float) and math.isfinite(v) else (float(v) if v.__class__.__name__ == "Decimal" else v)) for k, v in r.items()})
    return out
