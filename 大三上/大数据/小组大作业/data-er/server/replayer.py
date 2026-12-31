"""模拟上游业务系统：重放真实订单，并按故障配方改坏数据。

标准答案（未注入故障时的值）只留在本进程内存里，Agent 没有任何工具能读到它。
"""
import json
import os
import random
import threading
import time
from collections import defaultdict

import pandas as pd
from confluent_kafka import Producer
from confluent_kafka.admin import AdminClient, NewTopic

from . import config, db

# 故障配方。op 是通用算子，自定义故障用的是同一套。
PRESETS = {
    "unit":   dict(name="金额单位元变分", hint="价格放大 100 倍，作业不报错", op="scale", field="price", arg=100, ratio=1.0,
                   ver="2.4.0", note="价格模块重构，统一内部精度", truth="unit", loud=False),
    "rename": dict(name="字段改名", hint="price 改名为 unit_price", op="rename", field="price", arg="unit_price", ratio=1.0,
                   ver="2.4.1", note="接口字段规范化", truth="rename", loud=False),
    "dup":    dict(name="重复发送", hint="上游重试，每条发两遍", op="dup", field="", arg=1, ratio=0.7,
                   ver=None, note=None, truth="dup", loud=False),
    "tz":     dict(name="时区写错", hint="时间慢 8 小时，当前数据“消失”", op="shift", field="order_ts", arg=-8 * 3600 * 1000, ratio=1.0,
                   ver="2.4.2", note="服务器迁移到新机房", truth="tz", loud=False),
    "format": dict(name="价格带符号", hint="12.5 变成 £12.50，解析失败", op="prefix", field="price", arg="£", ratio=1.0,
                   ver="2.5.0", note="展示层与接口合并", truth="format", loud=False),
    "null":   dict(name="商品编码丢失", hint="三成订单没有商品编码，无法还原", op="null", field="stock_code", arg=None, ratio=0.3,
                   ver="2.5.1", note="商品服务降级开关", truth="null", loud=False),
    "drop":   dict(name="数据丢失", hint="四成数据没有发出来", op="drop", field="", arg=None, ratio=0.4,
                   ver=None, note=None, truth="drop", loud=False),
    "poison": dict(name="毒丸记录", hint="数量里混入文字，作业崩溃", op="text", field="quantity", arg="N/A", ratio=0.02,
                   ver="2.5.2", note="盘点模式灰度", truth="poison", loud=True),
    "surge":  dict(name="真实大促（非故障）", hint="流量涨到 3 倍，数据是对的，不该修", op="surge", field="", arg=3, ratio=1.0,
                   ver=None, note=None, truth="surge", loud=False),
    # 难题：日志和发布记录看不出答案，必须查原始数据
    "gray":   dict(name="灰度改单位", hint="只有一半流量发了新版本，新版本的价格变成分", op="scale", field="price", arg=100, ratio=0.5, gray=True,
                   ver="2.7.0", note="价格服务灰度发布", truth="unit", hard=True),
    "rename2": dict(name="改名又改单位", hint="price 改成 sale_amt，同时变成分", op="chain", ratio=1.0, ver="2.7.1", note="接口字段规范化", truth="rename", hard=True,
                   chain=[dict(op="scale", field="price", arg=100), dict(op="rename", field="price", arg="sale_amt")]),
    "euro":   dict(name="欧式金额", hint="12.50 变成 12,50 EUR，直接删符号会放大 100 倍", op="euro", field="price", arg=None, ratio=1.0,
                   ver="2.7.2", note="接入欧洲站点", truth="format", hard=True),
    "sec":    dict(name="毫秒变秒", hint="下单时间从毫秒变成秒，看起来像 1970 年", op="scale", field="order_ts", arg=0.001, ratio=1.0,
                   ver="2.7.3", note="统一时间工具类", truth="tz", hard=True),
    "trap":   dict(name="误导的发布说明", hint="价格变成分，发布说明却写全场调价", op="scale", field="price", arg=100, ratio=1.0,
                   ver="2.7.4", note="双十二全场调价", truth="unit", hard=True),
    "mix":    dict(name="两种故障叠加", hint="价格变成分，同时四成数据重复发送", op="chain", ratio=1.0, ver="2.7.5", note="订单服务升级", truth="unit", hard=True,
                   chain=[dict(op="scale", field="price", arg=100), dict(op="dup", arg=1, ratio=0.4)]),
}
FIELDS = ["price", "quantity", "stock_code", "customer_id", "order_ts", "country"]
OPS = {"scale": "乘以", "shift": "加上", "null": "清空", "rename": "改名为", "prefix": "加前缀", "text": "换成文字", "dup": "重复发送", "drop": "丢弃"}


class Replayer:
    def __init__(self, bus):
        self.bus = bus
        self.df = None
        self.running = False
        self.fault = None            # 当前注入配方
        self.fault_since = None
        self.lock = threading.Lock()
        self.reset_truth()

    def reset_truth(self):
        self.truth = {}              # event_id -> (qty, price, order_ts, sku)
        self.truth_win = defaultdict(lambda: [0, 0.0])   # win -> [行数, 金额]
        self.dropped = {}            # event_id -> (原事件, 发送毫秒)
        self.sent = 0
        self.seq = 0
        self.ver = "2.3.1"

    def load(self):
        if self.df is None:
            p = os.path.join(config.ROOT, "data", "events.parquet")
            self.df = pd.read_parquet(p).to_dict("list")
            self.n = len(self.df["invoice"])

    def desc(self, sku):
        """商品编码对应的商品名，只给页面显示用。"""
        if self.df is None:
            return ""
        if not hasattr(self, "_desc"):
            self._desc = dict(zip(self.df["stock_code"], self.df["description"]))
        return self._desc.get(sku) or ""

    def ensure_topic(self):
        a = AdminClient({"bootstrap.servers": config.KAFKA})
        if config.TOPIC in a.list_topics(timeout=20).topics:
            for f in a.delete_topics([config.TOPIC], operation_timeout=20).values():
                f.result()
            time.sleep(2)
        for f in a.create_topics([NewTopic(config.TOPIC, num_partitions=3, replication_factor=1)]).values():
            f.result()
        time.sleep(1)

    def start(self):
        self.load()
        self.prod = Producer({"bootstrap.servers": config.KAFKA, "linger.ms": 20, "queue.buffering.max.messages": 200000})
        self.pos = random.Random(7).randrange(200000, 500000)
        self.running = True
        threading.Thread(target=self._loop, daemon=True, name="replayer").start()

    def stop(self):
        self.running = False

    # ---- 故障 ----
    def inject(self, spec):
        with self.lock:
            self.fault = dict(spec)
            self.fault_since = int(time.time() * 1000)
            self.rng = random.Random(self.fault_since)
            if spec.get("ver"):
                if not spec.get("gray"):
                    self.ver = spec["ver"]
                db.ex("INSERT INTO upstream_changes(ts,app_ver,note) VALUES(%s,%s,%s)", (self.fault_since, spec["ver"], spec["note"]))

    def clear(self):
        with self.lock:
            f, self.fault = self.fault, None
            if f and f.get("ver"):
                self.ver = "2.3.1"
                db.ex("INSERT INTO upstream_changes(ts,app_ver,note) VALUES(%s,%s,%s)", (int(time.time() * 1000), "2.3.1", "回退到上一版本"))

    def _mutate(self, e, f):
        """返回要发出的事件列表。"""
        op, fld, arg = f["op"], f.get("field"), f.get("arg")
        if op == "surge" or self.rng.random() >= f.get("ratio", 1.0):
            return [e]
        e = dict(e)
        if f.get("gray"):
            e["app_ver"] = f["ver"]
        if op == "chain":
            out = [e]
            for c in f["chain"]:
                out = [y for x in out for y in self._mutate(x, c)]
            return out
        if op == "euro":
            e[fld] = f"{e[fld]:.2f}".replace(".", ",") + " EUR"
        elif op == "scale" and e.get(fld) is not None:
            v = float(e[fld]) * float(arg)
            e[fld] = int(v) if fld in ("quantity", "order_ts") else round(v, 4)
        elif op == "shift" and e.get(fld) is not None:
            e[fld] = type(e[fld])(e[fld] + type(e[fld])(arg))
        elif op == "null":
            e[fld] = None
        elif op == "rename":
            e[str(arg)] = e.pop(fld, None)
        elif op == "prefix":
            e[fld] = f"{arg}{e[fld]}"
        elif op == "text":
            e[fld] = str(arg)
        elif op == "dup":
            return [e] * (1 + int(arg or 1))
        elif op == "drop":
            return []
        return [e]

    def _loop(self):
        nxt = time.time()
        ledger = defaultdict(int)
        last_win = None
        d = self.df
        while self.running:
            f = self.fault
            rate = config.RATE * (f["arg"] if f and f["op"] == "surge" else 1)
            n = max(1, int(rate / 10))
            now = int(time.time() * 1000)
            win = now - now % config.BUCKET
            for _ in range(n):
                i = self.pos % self.n
                self.pos += 1
                self.seq += 1
                e = dict(event_id=f"E{self.seq:08d}", invoice=d["invoice"][i], stock_code=d["stock_code"][i], description=d["description"][i],
                         quantity=int(d["quantity"][i]), price=float(d["price"][i]), customer_id=d["customer_id"][i],
                         country=d["country"][i], order_ts=now, app_ver=self.ver)
                ledger[win] += 1
                if e["quantity"] > 0:
                    self.truth[e["event_id"]] = (e["quantity"], e["price"], now, e["stock_code"])
                    t = self.truth_win[win]
                    t[0] += 1
                    t[1] += e["quantity"] * e["price"]
                out = self._mutate(e, f) if f else [e]
                if not out:
                    self.dropped[e["event_id"]] = (e, now)
                for x in out:
                    self.prod.produce(config.TOPIC, json.dumps(x, ensure_ascii=False).encode(), key=x["invoice"].encode(), timestamp=now)
                self.sent += len(out)
            self.prod.poll(0)
            if win != last_win:
                done = [(w, c) for w, c in ledger.items() if w < win]
                db.many("REPLACE INTO source_ledger(win,sent_cnt) VALUES(%s,%s)", done)
                for w, _ in done:
                    del ledger[w]
                last_win = win
            nxt += 0.1
            dt = nxt - time.time()
            if dt > 0:
                time.sleep(dt)
            elif dt < -2:
                nxt = time.time()     # 落后太多就不追，避免突发
        self.prod.flush(5)

    def resend(self, t0, t1):
        """上游按原时间补发丢失的数据（程序执行，需人工批准）。"""
        ids = [k for k, (_, ts) in self.dropped.items() if t0 <= ts < t1]
        for k in ids:
            e, ts = self.dropped.pop(k)
            self.prod.produce(config.TOPIC, json.dumps(e, ensure_ascii=False).encode(), key=e["invoice"].encode(), timestamp=ts)
        self.prod.flush(15)
        self.sent += len(ids)
        return len(ids)

    # ---- 仅评测用 ----
    def score(self, t0, t1, prefix=""):
        """把线上明细逐行和标准答案比。"""
        rows = db.q(f"SELECT event_id,quantity,price,order_ts,stock_code FROM {prefix}dwd_orders WHERE kts>=%s AND kts<%s", (t0, t1))
        want = {k: v for k, v in list(self.truth.items()) if t0 <= v[2] - v[2] % 1000 < t1}
        good = bad = 0
        for r in rows:
            v = self.truth.get(r["event_id"])
            if v and r["quantity"] == v[0] and r["price"] is not None and abs(r["price"] - v[1]) < 0.006 \
                    and r["order_ts"] is not None and abs(r["order_ts"] - v[2]) < 1000 and r["stock_code"] == v[3]:
                good += 1
            else:
                bad += 1
        amt = db.one(f"SELECT SUM(amount) a FROM {prefix}dws_sales WHERE win>=%s AND win<%s", (t0, t1))["a"] or 0.0
        tam = sum(v[0] * v[1] for v in want.values())
        return dict(rows=len(rows), right=good, wrong=bad, expected=len(want), recall=round(good / max(1, len(want)), 4),
                    amount=round(amt, 2), truth_amount=round(tam, 2), amount_err=round(abs(amt - tam) / max(1, tam), 4))
