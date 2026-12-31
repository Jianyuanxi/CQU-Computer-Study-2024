"""对比实验结果：读 data/eval.jsonl，判定每组对不对。测试脚本和页面共用这一份判定。"""
import json
import os

from . import config

KEYS = ["unit", "rename", "dup", "tz", "format", "null", "drop", "poison", "surge"]
HARD = ["gray", "rename2", "euro", "sec", "trap", "mix"]
ROOT_OK = {"gray": ("unit",), "rename2": ("rename", "unit"), "euro": ("format",), "sec": ("tz", "unit"), "trap": ("unit",), "mix": ("unit", "dup")}
FILE = os.path.join(config.ROOT, "data", "eval.jsonl")


def good(sc, key):
    """修好了：几乎没有错的明细；能还原的还要一条不少（商品编码丢失无法还原，只要求隔离掉坏的；毒丸同理）。"""
    return bool(sc) and sc["rows"] > 0 and sc["wrong"] / sc["rows"] < .005 and sc["recall"] >= (.6 if key == "null" else .95 if key == "poison" else .99)


def fixed(key, typ, sc, ended=True):
    """真实大促的“修好”指没有去改它。"""
    return typ == "no_action" if key == "surge" else ended and good(sc, key)


def judge(r):
    """一条结果 → 各组判定。None 表示没跑。"""
    k, b = r["key"], r.get("base") or {}
    ru, lo = b.get("rule"), b.get("log")
    ok = ROOT_OK.get(k, (k,))
    return dict(key=k, hard=k in HARD, mode=r["mode"], rule_root=ru["root"] in ok if ru else None,
                log_root=lo.get("root") in ok if lo else None,
                # 日志组的错误方案：没有验证环节就会直接上线；括号里的检查项说明影子验证能不能拦住
                log_blocked=bool(lo.get("checks_failed") or lo.get("error")) if lo else None,
                # 日志组选补发时同样能补回来，按修好算
                log_fixed=(fixed(k, lo.get("type"), lo.get("score")) or (k == "drop" and lo.get("type") == "backfill")) if lo else None,
                root=r["root"] in ok, fixed=fixed(k, r["type"], r["score"], r["status"] == "resolved"),
                tries=r["tries"], detect=r["detect"], report=r["report"], total=r["total"], yuan=r["meter"]["yuan"], status=r["status"])


def summary():
    last, n = {}, 0
    if os.path.exists(FILE):
        for ln in open(FILE, encoding="utf-8"):
            r = json.loads(ln)
            if r["mode"] == "live" and r["key"] in KEYS + HARD:
                last[r["key"]] = r
                n += 1
    return dict(rows=[judge(last[k]) for k in KEYS + HARD if k in last], runs=n)
