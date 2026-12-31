"""端到端：对正在运行的服务逐个注入故障，自动批准，按标准答案打分。
用法：python tests/e2e.py [--compare] [故障名 ...]   结果追加到 data/eval.jsonl
--compare 在批准前另跑两个对照组（规则、只给日志），最后打印对比表
"""
import json
import os
import sys
import time

import requests

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from server import evalres  # noqa: E402

U = "http://127.0.0.1:8600/api"
S = requests.Session()
S.trust_env = False
get = lambda p: S.get(U + p, timeout=60).json()


def post(p, **b):
    r = S.post(U + p, json=b, timeout=240)
    return r.json()


def wait(cond, sec, every=2):
    end = time.time() + sec
    while time.time() < end:
        s = get("/state")
        if cond(s):
            return s
        time.sleep(every)
    raise TimeoutError(json.dumps({"phase": s["phase"], "status": (s["incident"] or {}).get("status")}, ensure_ascii=False))


END = ("resolved", "rolled_back", "closed", "stuck", "rejected")


def one(key):
    post("/start")
    wait(lambda s: s["phase"] == "normal", 200)
    t = time.time()
    print(key, "注入", post("/inject", key=key), flush=True)
    s = wait(lambda s: s["incident"], 60)
    t_det = time.time() - t
    s = wait(lambda s: s["incident"]["status"] in ("awaiting",) + END, 400)
    t_rep = time.time() - t
    i = s["incident"]
    base = post("/baseline") if COMPARE and i["status"] == "awaiting" else None
    if i["status"] == "awaiting":
        post("/approve", hash=i["proposal"]["hash"])
        s = wait(lambda s: s["incident"]["status"] in END, 150)
        i = s["incident"]
    r = dict(key=key, mode=i["mode"], status=i["status"], root=(i["report"] or {}).get("root_cause"), type=(i["proposal"] or {}).get("type"),
             detect=round(t_det, 1), report=round(t_rep, 1), total=round(time.time() - t, 1), base=base, tries=i["tries"], meter=i["meter"],
             signals=[x["key"] for x in i["signals"]], score=get("/score"), bad=[c["name"] + c["got"] for c in (i["proposal"] or {}).get("checks", []) if not c["ok"]])
    print(json.dumps(r, ensure_ascii=False), flush=True)
    with open(os.path.join(os.path.dirname(__file__), "..", "data", "eval.jsonl"), "a", encoding="utf-8") as f:
        f.write(json.dumps(r, ensure_ascii=False) + "\n")
    if i["status"] in ("stuck", "rolled_back"):
        for x in i["steps"]:
            print("   ", x["kind"], x["title"], x["text"][:300], flush=True)
    post("/clear")
    time.sleep(1)
    post("/stop")
    time.sleep(2)
    return r


def table(rs):
    """三组对比表，判定规则在 server/evalres.py。"""
    print("\n故障 | 规则-根因 | 日志-根因 | 日志-修好 | 完整-根因 | 完整-修好 | 完整-方案次数 | 完整-秒 | 完整-元")
    tot = dict(a=0, b=0, c=0, d=0, e=0)
    for r in rs:
        j = evalres.judge(r)
        ok = [j[x] for x in ("rule_root", "log_root", "log_fixed", "root", "fixed")]
        for n, v in zip("abcde", ok):
            tot[n] += bool(v)
        print(" | ".join([r["key"]] + ["未跑" if v is None else "对" if v else "错" for v in ok] + [str(r["tries"]), str(r["report"]), str(r["meter"]["yuan"])]))
    print("合计", {"规则根因": tot["a"], "日志根因": tot["b"], "日志修好": tot["c"], "完整根因": tot["d"], "完整修好": tot["e"], "故障数": len(rs)})


COMPARE = "--compare" in sys.argv
done = []
for k in [a for a in sys.argv[1:] if a[0] != "-"] or ["unit", "rename", "dup", "tz", "format", "null", "drop", "poison", "surge"]:
    try:
        done.append(one(k))
    except Exception as e:
        print(k, "失败", repr(e)[:400], flush=True)
        post("/stop")
if COMPARE and done:
    table(done)
