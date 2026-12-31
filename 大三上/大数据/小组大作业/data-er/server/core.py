"""系统主体：流水线启停、异常检测、事故单状态机、审批执行。"""
import json
import math
import re
import threading
import time
import traceback
import uuid

import pandas as pd

from . import config, db, flink, tools, verify
from .agent import Agent, new_meter
from .replayer import FIELDS, OPS, PRESETS, Replayer

B = config.BUCKET
WARM = 6           # 至少这么多个正常桶才开始检测


def now():
    return int(time.time() * 1000)


class System:
    def __init__(self):
        self.subs = []
        self.lock = threading.RLock()
        self.rep = Replayer(self)
        self.agent = Agent(self)
        self.phase = "idle"
        self.job = self.mon = None
        self.reset_vars()

    def reset_vars(self):
        self._board_ts = 0
        self.clean_sql, self.extra = flink.DEFAULT_CLEAN, []
        self.job_start = 0
        self.session = 0
        self.incidents = []
        self.inc = None
        self.base = []            # 健康桶
        self.muted = {}           # 信号 -> 连续正常桶数
        self.cleared_at = 0
        self.last_win = 0
        self.run_no = 0
        self.history = []         # 生效过的版本
        self.auto_backfill = None
        self.force_paused = False

    # ---------- 事件推送 ----------
    def emit(self, typ, data):
        msg = json.dumps({"type": typ, "data": data}, ensure_ascii=False, default=str)
        for s in list(self.subs):
            s(msg)

    def view(self, inc):
        return {k: v for k, v in inc.items() if not k.startswith("_")} if inc else None

    def push(self, inc):
        if not any(i is inc for i in self.incidents):
            return                # 流水线重启过，旧排查线程的结果作废
        inc["updated"] = now()
        if inc is self.inc:
            self.emit("incident", self.view(inc))
        db.ex("REPLACE INTO incidents VALUES(%s,%s,%s)", (inc["id"], json.dumps(self.view(inc), ensure_ascii=False, default=str), inc["updated"]))

    def step(self, inc, kind, title, text="", extra=None):
        s = dict(ts=now(), kind=kind, title=title, text=text or "", extra=extra or {})
        inc["steps"].append(s)
        self.push(inc)
        return s

    def audit(self, actor, action, detail=""):
        db.ex("INSERT INTO audit_log(ts,actor,action,detail) VALUES(%s,%s,%s,%s)", (now(), actor, action, detail[:2000]))
        self.emit("audit", dict(ts=now(), actor=actor, action=action, detail=detail[:300]))

    def toast(self, text, level="info"):
        self.emit("toast", dict(text=text, level=level))

    def next_run(self):
        self.run_no += 1
        return self.run_no

    # ---------- 启停 ----------
    def start(self):
        with self.lock:
            if self.phase not in ("idle", "stopped", "error"):
                return
            self.phase = "starting"
        threading.Thread(target=self._start, daemon=True).start()

    def _start(self):
        try:
            self.emit("boot", "清理上一轮的作业和数据")
            self.rep.stop()
            for j in flink.jobs():
                if j["state"] in ("RUNNING", "RESTARTING", "CREATED", "FAILING"):
                    flink.cancel(j["jid"])
            self.reset_vars()
            for t in "dwd_orders dws_sales quarantine dq_metrics source_ledger upstream_changes incidents audit_log".split():
                db.ex(f"TRUNCATE {t}")
            for r in db.q("SELECT table_name n FROM information_schema.tables WHERE table_schema='er' AND (table_name LIKE 'sh%%\\_%%' OR table_name LIKE 'bak\\_%%')".replace("%%", "%")):
                db.ex(f"DROP TABLE `{r['n']}`")
            if not db.one("SELECT COUNT(*) c FROM sku_profile")["c"]:
                p = pd.read_csv(f"{config.ROOT}/data/sku_profile.csv", dtype={"stock_code": str})
                db.many("INSERT INTO sku_profile VALUES(%s,%s,%s,%s)", [tuple(x) for x in p.itertuples(index=False)])
            self.emit("boot", "重建 Kafka 主题")
            self.rep.reset_truth()
            self.rep.fault = None
            self.rep.ensure_topic()
            self.session = now()
            db.many("INSERT INTO upstream_changes(ts,app_ver,note) VALUES(%s,%s,%s)",
                    [(self.session - 5 * 86400_000, "2.3.0", "优惠券功能上线"), (self.session - 2 * 86400_000, "2.3.1", "修复登录页样式")])
            self.emit("boot", "提交质量监测作业")
            self.mon = flink.submit(*flink.monitor_job_sql(self.session))
            self.emit("boot", "提交订单实时数仓作业")
            self._deploy_job(self.clean_sql, self.extra, self.session)
            self.history = [dict(ts=now(), ver=1, what="初始版本", sql=self.clean_sql)]
            self.rep.start()
            self.phase = "warming"
            self.audit("系统", "启动流水线")
            threading.Thread(target=self._detect_loop, daemon=True, name="detector").start()
        except Exception as e:
            traceback.print_exc()
            self.phase = "error"
            self.emit("boot", f"启动失败：{e}")

    def stop(self):
        self.phase = "stopped"
        self.rep.stop()
        for j in (self.job, self.mon):
            try:
                flink.cancel(j)
            except Exception:
                pass

    def _deploy_job(self, sql, extra, start_ms, savepoint=None):
        d, m, n = flink.main_job_sql(sql, extra, start_ms)
        self.job = flink.submit(d, m, n, savepoint)
        self.clean_sql, self.extra, self.job_start = sql, extra, start_ms

    # ---------- 故障注入 ----------
    def inject(self, key=None, custom=None):
        if self.phase not in ("normal", "warming"):
            raise ValueError("流水线还没启动")
        if self.phase == "warming":
            raise ValueError("正在学习正常水平，请稍等")
        if self.rep.fault:
            raise ValueError("已有一个故障在进行，先恢复上游")
        if self.inc and self.inc["status"] not in ("resolved", "rejected", "closed", "rolled_back"):
            raise ValueError("上一个事故还没处理完")
        n = self.settle()
        if n:
            raise ValueError(f"上游刚恢复，等 {n} 秒再注入下一个故障")
        if custom:
            op, fld = custom.get("op"), custom.get("field")
            if op not in OPS or (op not in ("dup", "drop") and fld not in FIELDS):
                raise ValueError("自定义故障参数不合法")
            ratio = min(1.0, max(0.02, float(custom.get("ratio", 1))))
            arg = custom.get("arg")
            if op in ("scale", "shift"):
                arg = float(arg)
                if not math.isfinite(arg) or fld not in ("price", "quantity", "order_ts"):
                    raise ValueError("乘以/加上只能用于单价、数量、下单时间，且要填数字")
            if op == "rename" and not re.match(r"^[a-z][a-z0-9_]{1,30}$", str(arg or "")):
                raise ValueError("新字段名只能用小写字母、数字、下划线")
            spec = dict(name=f"自定义：{fld or '整条'} {OPS[op]} {'' if arg is None else arg}", op=op, field=fld, arg=arg, ratio=ratio,
                        ver="2.6.0", note="例行发布", truth="custom")
        else:
            spec = dict(PRESETS[key], key=key)
        self.rep.inject(spec)
        self.audit("演示者", "注入故障", spec["name"])
        self.emit("fault", dict(name=spec["name"], since=self.rep.fault_since))

    def settle(self):
        """上一个故障的信号要连续正常 3 个桶才恢复报警，返回大约还要等几秒。此前注入会报不出警。"""
        if self.rep.fault or self.phase != "normal":
            return 0
        c = [v for k, v in list(self.muted.items()) if k != "job"]
        if not c:
            return 0
        n, w = max(1, 3 - min(c)), self.last_win + B
        clean = -(-self.cleared_at // B) * B       # 恢复之后第一个完整的桶
        if w < clean:
            n, w = 3, clean
        return max(1, math.ceil((w + n * B + 5000 - now()) / 1000))

    def clear_fault(self):
        # 先停故障再记账：数据库连不上也不能让"恢复"失败
        try:
            self.rep.clear()
            self.cleared_at = now()
            self.audit("演示者", "上游恢复正常")
        except Exception:
            traceback.print_exc()
        self.emit("fault", None)

    # ---------- 异常检测：规则 + 窗口统计，不用大模型 ----------
    def _detect_loop(self):
        sid = self.session
        while self.session == sid and self.phase not in ("stopped", "error"):
            try:
                self._tick()
            except Exception:
                traceback.print_exc()
            time.sleep(1)

    def _signals(self, w):
        m = db.one("SELECT * FROM dq_metrics WHERE win=%s", (w,))
        led = db.one("SELECT sent_cnt c FROM source_ledger WHERE win=%s", (w,))
        if not led:
            return None, None
        sent = int(led["c"])
        if not m:
            return (None, None) if now() - w < 45_000 else ([("ledger", "数据对不上账", f"上游申报 {sent} 条，一条也没收到")], None)
        raw, uq = int(m["raw_cnt"]), int(m["uniq_cnt"])
        n = max(1, raw)
        sg = []
        pct = lambda x: f"{x * 100:.1f}%"
        if (sent - uq) / max(1, sent) > 0.03:
            sg.append(("ledger", "数据对不上账", f"上游申报 {sent} 条，只收到 {uq} 条，少 {pct((sent - uq) / sent)}"))
        if (raw - uq) / n > 0.02:
            sg.append(("dup", "重复数据", f"{raw} 条消息里只有 {uq} 个不同的 event_id，重复 {pct((raw - uq) / n)}"))
        for k, lab in (("price", "单价"), ("qty", "数量"), ("sku", "商品编码"), ("customer", "客户"), ("ts", "下单时间")):
            r = int(m[f"null_{k}"]) / n
            if r > 0.02:
                sg.append((f"null_{k}", f"{lab}为空", f"空值率 {pct(r)}，平时为 0"))
        for k, lab in (("price", "单价"), ("qty", "数量")):
            r = int(m[f"bad_{k}"]) / n
            if r > 0.005:
                sg.append((f"bad_{k}", f"{lab}无法解析", f"{pct(r)} 的值不是数字"))
        r = int(m["late_cnt"] or 0) / n
        if r > 0.02:
            sg.append(("late", "下单时间异常", f"{pct(r)} 的数据下单时间与到达时间相差超过 2 分钟"))
        if len(self.base) >= WARM:
            for k, lab, lim in (("log_price", "单价", math.log(2.2)), ("log_qty", "数量", math.log(3.5))):
                if m[k] is not None:
                    b = sum(x[k] for x in self.base) / len(self.base)
                    d = float(m[k]) - b
                    if abs(d) > lim:
                        sg.append((k, f"{lab}水平突变", f"平均水平变成平时的 {math.exp(d):.2f} 倍"))
            bs = sum(x["sent"] for x in self.base) / len(self.base)
            if sent > 1.7 * bs or sent < 0.5 * bs:
                sg.append(("volume", "流量异常", f"上游每 10 秒 {sent} 条，平时约 {bs:.0f} 条"))
        return sg, dict(win=w, sent=sent, log_price=float(m["log_price"] or 0), log_qty=float(m["log_qty"] or 0))

    def _tick(self):
        # 响亮的故障：作业崩溃
        st = flink.state(self.job)
        busy = self.inc and self.inc["status"] in ("deploying", "rechecking")
        if st in ("FAILED", "RESTARTING") and not busy and "job" not in self.muted:
            t = now()
            self._raise(t - t % B - B, [("job", "作业崩溃", f"订单实时数仓作业状态 {st}")])
        w = now() - 4000
        w -= w % B + B          # 最近一个已结束且留了 4 秒落库时间的桶
        if w <= self.last_win or w < self.session - self.session % B + B:
            return
        sg, stat = self._signals(w)
        if sg is None:
            return
        self.last_win = w
        keys = {s[0] for s in sg}
        for k in list(self.muted):
            self.muted[k] = 0 if k in keys else self.muted[k] + 1
            if self.muted[k] >= 3 and k != "job":
                del self.muted[k]
        if "job" in self.muted and not self.rep.fault and st == "RUNNING":
            self.muted.pop("job", None)
        if self.auto_backfill and self.rep.dropped:
            self.rep.resend(self.auto_backfill, w + B)
        live = [s for s in sg if s[0] not in self.muted]
        if not sg and stat:
            self.base = (self.base + [stat])[-18:]
        if self.phase == "warming" and len(self.base) >= WARM:
            self.phase = "normal"
            self.emit("phase", "normal")
        if live and self.phase == "normal":
            self._raise(w, live)

    def _raise(self, w, sig):
        with self.lock:
            inc = self.inc
            if inc and inc["status"] not in ("resolved", "rejected", "closed", "rolled_back"):
                have = {s["key"] for s in inc["signals"]}
                new = [s for s in sig if s[0] not in have]
                if new and inc["status"] in ("open", "diagnosing"):
                    inc["signals"] += [dict(key=a, name=b, detail=c, ts=now()) for a, b, c in new]
                    self.push(inc)
                return
            last = self.base[-1]["win"] if self.base else w - B
            fw = min(w, last + B) if w - last < 6 * B else w
            t0 = max(fw - 6 * B, self.session - self.session % B + B)
            inc = dict(id="INC-" + tools.ts_text(now()).replace(":", ""), opened=now(), fault_win=fw, t0=t0, status="open", steps=[], proposal=None, report=None,
                       signals=[dict(key=a, name=b, detail=c, ts=now()) for a, b, c in sig], meter=new_meter(), tries=0, chat=[], data_prop=None,
                       injected_at=self.rep.fault_since if self.rep.fault else None, mode=self.agent.llm.mode, _msgs=[])
            self.inc = inc
            self.incidents.append(inc)
        self.step(inc, "alarm", "监测到异常：" + "、".join(s["name"] for s in inc["signals"]), "；".join(s["detail"] for s in inc["signals"]))
        self.audit("监测", "发现异常", inc["signals"][0]["detail"])
        threading.Thread(target=self._diagnose, args=(inc,), daemon=True).start()

    # ---------- Agent ----------
    def _diagnose(self, inc, revise=None, again=False):
        try:
            if revise is None and not again:
                time.sleep(11)           # 等同一故障的其他信号合并，也让故障后样本足够
            inc["status"] = "diagnosing"
            inc.setdefault("t_diag", now())
            self.push(inc)
            out = self.agent.revise(inc, revise) if revise else self.agent.diagnose(inc)
            inc["t_report"] = now()
            if inc["report"]:
                inc["status"] = "awaiting"
                self.step(inc, "report", "诊断报告已提交，等待批准", inc["report"]["title"])
            else:
                inc["status"] = "stuck"
                self.step(inc, "stuck", "没有得到可批准的方案，需要人工处理", out or "")
        except Exception as e:
            traceback.print_exc()
            inc["status"] = "stuck"
            self.step(inc, "stuck", "排查中断", str(e)[:400])

    def retry(self):
        inc = self.inc
        with self.lock:
            if not inc or inc["status"] != "stuck" or inc.get("_busy"):
                return
            inc.update(status="diagnosing", tries=0, report=None, proposal=None)
        self.push(inc)
        threading.Thread(target=self._diagnose, args=(inc, None, True), daemon=True).start()

    # ---------- 审批 ----------
    def approve(self, h):
        inc = self.inc
        with self.lock:
            if not inc or inc["status"] != "awaiting":
                raise ValueError("当前没有待批准的方案")
            if inc.get("_busy"):
                raise ValueError("Agent 正在回答追问，等它答完再批准")
            p = inc["proposal"]
            if not p["passed"]:
                raise ValueError("程序拒绝：方案没有通过影子验证，不能上线")
            if p["hash"] != h:
                raise ValueError("程序拒绝：批准的方案与当前方案不是同一份")
            inc["status"] = "deploying"
        inc["t_approve"] = now()
        self.audit("人工", "批准方案", f"{inc['id']} 方案 {h}")
        self.step(inc, "approve", "人工已批准，程序开始执行", f"方案编号 {h}")
        threading.Thread(target=self._execute, args=(inc,), daemon=True).start()

    def reject(self, text, revise):
        inc = self.inc
        with self.lock:
            if not inc or inc["status"] not in ("awaiting", "stuck"):
                raise ValueError("当前没有待处理的方案")
            if inc.get("_busy"):
                raise ValueError("Agent 正在回答追问，等它答完再操作")
            inc["status"] = "diagnosing" if revise else "rejected"
        self.audit("人工", "要求修改方案" if revise else "驳回方案", text)
        self.step(inc, "reject", "人工要求修改方案" if revise else "人工驳回，线上保持不变", text)
        if revise:
            inc["status"] = "diagnosing"
            threading.Thread(target=self._diagnose, args=(inc, text), daemon=True).start()
        else:
            self._mute(inc)
            self.push(inc)

    def _mute(self, inc):
        for s in inc["signals"]:
            self.muted[s["key"]] = 0
        # 方案生效后原始消息仍可能是坏的，同一故障的相关信号一起静默，直到上游恢复
        for k in ("ledger", "dup", "null_price", "null_qty", "null_sku", "null_customer", "null_ts", "bad_price", "bad_qty", "late", "log_price", "log_qty", "volume"):
            if self.rep.fault:
                self.muted.setdefault(k, 0)

    def _roll(self, inc, i, names=None):
        """记录上线进行到第几步，给页面画进度"""
        if names:
            inc["roll"] = dict(names=names, ts=[], i=0, ok=None, n=0, bad=[])
        r = inc["roll"]
        r["i"] = i
        r["ts"].append(now())
        self.push(inc)

    def _execute(self, inc):
        p = inc["proposal"]
        try:
            if p["type"] == "no_action":
                inc["status"] = "closed"
                self._mute(inc)
                self.step(inc, "done", "判定为真实波动，线上没有任何改动", "")
                return self._finish(inc)
            if p["type"] == "backfill":
                self._roll(inc, 0, ["上游补发", "等数据追上", "线上复查"])
                n = self.rep.resend(inc["t0"], now())
                self.auto_backfill = inc["t0"]
                self.step(inc, "exec", f"上游已补发 {n:,} 条，缺口消失前持续补发", "")
                self._mute(inc)
                return self._recheck(inc, rollback=None)
            tag = inc["id"].replace("-", "").lower()
            old = dict(sql=self.clean_sql, extra=self.extra, start=self.job_start)
            self._roll(inc, 0, ["停旧作业", "备份旧结果", "新作业重算", "等数据追上", "线上复查"])
            self.step(inc, "exec", "停止旧作业并留存档", "存档只用于回滚旧作业，不给新作业用")
            sp = flink.stop_with_savepoint(self.job)
            t0 = inc["t0"]
            self._roll(inc, 1)
            self.step(inc, "exec", "备份受影响的结果", f"从 {tools.ts_text(t0)} 起的明细、汇总、隔离区")
            verify.backup(tag, t0)
            verify.wipe(t0, self.session)
            self._roll(inc, 2)
            self.step(inc, "exec", "新作业从故障前 1 分钟重算", f"起点 {tools.ts_text(t0)}，覆盖错误结果")

            def rollback():
                flink.cancel(self.job)
                verify.restore(tag, t0)
                # 旧作业崩溃过就没有存档，只能从原起点重算
                self._deploy_job(old["sql"], old["extra"], old["start"] if sp else t0, sp)
            try:
                self._deploy_job(p["clean_sql"], p["extra"], t0)
            except Exception as e:
                rollback()
                inc["status"] = "rolled_back"
                self._mute(inc)
                self.step(inc, "rollback", "新作业提交失败，已自动回滚", str(e)[:300])
                return self._finish(inc)
            self.history.append(dict(ts=now(), ver=len(self.history) + 1, what=inc["report"]["title"], sql=p["clean_sql"]))
            self._mute(inc)
            self._recheck(inc, rollback)
        except Exception as e:
            traceback.print_exc()
            inc["status"] = "stuck"
            self.step(inc, "stuck", "执行出错，需要人工处理", str(e)[:400])

    def _recheck(self, inc, rollback):
        inc["status"] = "rechecking"
        r = inc["roll"]
        last = len(r["names"]) - 1
        self._roll(inc, last - 1)
        want = now() - now() % B + B          # 至少等到下一个完整桶
        ck = []
        for k in range(14):
            time.sleep(4)
            t1 = now() - 5000
            t1 -= t1 % B
            final = t1 >= want
            try:
                ck = verify.run_checks("", inc["t0"], t1, inc["fault_win"])
            except Exception:
                if final:
                    raise
                continue            # 数据还没追上，等下一轮
            if r["i"] < last:
                self._roll(inc, last)
            r.update(ok=sum(1 for c in ck if c["ok"]), n=len(ck), bad=[c["name"] for c in ck if not c["ok"]])
            self.push(inc)
            if not final:
                continue
            if flink.state(self.job) == "RUNNING" and all(c["ok"] for c in ck):
                inc["recheck"] = ck
                inc["status"] = "resolved"
                inc["t_done"] = now()
                inc["compare"] = dict(t0=inc["t0"], t1=t1, prod=verify.series("", inc["t0"], t1))
                self.step(inc, "done", "线上复查通过，事故已恢复", f"查的是线上真实结果，{len(ck)} 项全部合格", {"checks": ck})
                self.audit("程序", "复查通过", inc["id"])
                return self._finish(inc)
        inc["recheck"] = ck
        bad = "；".join(f"{c['name']}（{c['got']}）" for c in ck if not c["ok"]) or "作业没有稳定运行"
        if not rollback:          # 补发没有改作业，没什么可回滚的
            inc["status"] = "stuck"
            self.step(inc, "stuck", "补发后复查没通过，需要人工处理", bad, {"checks": ck})
            self.audit("程序", "复查没通过", bad)
            return
        rollback()
        self.history.append(dict(ts=now(), ver=len(self.history) + 1, what="自动回滚", sql=self.clean_sql))
        inc["status"] = "rolled_back"
        self.step(inc, "rollback", "复查没通过，已自动回滚到修复前", bad, {"checks": ck})
        self.audit("程序", "自动回滚", bad)
        self._finish(inc)

    def _finish(self, inc):
        inc.setdefault("t_done", now())
        self.push(inc)

    # ---------- 补发核对 ----------
    def backfill_check(self, inc, t1):
        t0 = inc["t0"]
        time.sleep(1)
        led = int(db.one("SELECT COALESCE(SUM(sent_cnt),0) c FROM source_ledger WHERE win>=%s AND win<%s", (t0, t1))["c"])
        ok_n = int(db.one("SELECT COUNT(*) c FROM dwd_orders WHERE kts>=%s AND kts<%s", (t0, t1))["c"]) + \
            int(db.one("SELECT COUNT(*) c FROM quarantine WHERE kts>=%s AND kts<%s", (t0, t1))["c"])
        gap = led - ok_n
        ids = [k for k, (_, ts) in list(self.rep.dropped.items()) if t0 <= ts < t1]
        hit = 0
        for i in range(0, len(ids), 500):
            part = ids[i:i + 500]
            hit += int(db.one(f"SELECT COUNT(*) c FROM dwd_orders WHERE event_id IN ({','.join(['%s'] * len(part))})", part)["c"])
        ck = [dict(key="gap", name="补发条数等于对账缺口", ok=gap > 0 and abs(gap - len(ids)) <= max(5, 0.01 * gap), got=f"缺 {gap:,} 条，上游可补 {len(ids):,} 条", want="相差不超过 1%"),
              dict(key="uniq", name="补发数据不与现有数据重复", ok=hit == 0, got=f"重复 {hit} 条", want="0 条")]
        # 若流水线本身还有别的问题，补发解决不了
        rest = [c for c in verify.run_checks("", t0, t1, inc["fault_win"]) if c["key"] not in ("ledger",)]
        ck += rest
        return dict(checks=ck, passed=all(c["ok"] for c in ck), result=dict(gap=gap, resend=len(ids)))

    # ---------- 对已入库数据的修改（对话里提出） ----------
    def propose_data(self, inc, a):
        where = (a.get("where") or "").strip()
        bare = re.sub(r"'(?:[^'\\]|\\.|'')*'", "''", where)
        if not where or ";" in bare or "--" in bare or "/*" in bare or "#" in bare or db._FORBID.search(bare) or re.search(r"\b(select|union)\b", bare, re.I):
            return {"程序拒绝": "条件不合法：只能写对 dwd_orders 字段的普通条件"}
        act, fld, val = a.get("action"), a.get("field"), (a.get("value") or "").strip()
        if act == "update":
            if fld not in ("quantity", "price", "customer_id", "country", "stock_code"):
                return {"程序拒绝": "这个字段不允许修改"}
            if fld in ("quantity", "price"):
                if not re.fullmatch(rf"[\d.\s+\-*/()]*(?:{fld})?[\d.\s+\-*/()]*", val) or not val:
                    return {"程序拒绝": "新值只能是数字，或只含本字段与数字的算式"}
            elif not re.fullmatch(r"[\w .\-]{1,40}", val):
                return {"程序拒绝": "新值含有不允许的字符"}
        elif act != "move":
            return {"程序拒绝": "只支持 move 和 update"}
        try:
            # 条件由模型书写，试算用只读账号执行
            rows, _ = db.safe_select(f"SELECT COUNT(*) c, COUNT(DISTINCT country) k FROM dwd_orders WHERE ({where})")
            smp, _ = db.safe_select(f"SELECT event_id, stock_code, quantity, price, amount, country FROM dwd_orders WHERE ({where}) LIMIT 5")
        except ValueError as e:
            return {"程序拒绝": str(e)}
        n = int(rows[0]["c"])
        if n == 0:
            return {"程序拒绝": "没有匹配的数据"}
        if n > config.MAX_DATA_ROWS:
            self.audit("程序", "拒绝大范围修改", f"{n} 行，超过上限 {config.MAX_DATA_ROWS}")
            return {"程序拒绝": f"会影响 {n} 行，超过单次上限 {config.MAX_DATA_ROWS} 行"}
        import hashlib
        h = hashlib.sha256(json.dumps([act, where, fld, val]).encode()).hexdigest()[:10]
        inc["data_prop"] = dict(action=act, where=where, field=fld, value=val, rows=n, sample=tools.compact(smp), explain=a.get("explain", ""), hash=h, status="awaiting")
        self.push(inc)
        return {"ok": f"已试算：影响 {n} 行，等待人工批准", "样例": tools.compact(smp)}

    def approve_data(self, h, ok):
        inc = self.inc
        p = inc and inc.get("data_prop")
        if not p or p["status"] != "awaiting" or p["hash"] != h:
            raise ValueError("没有待批准的数据修改")
        if not ok:
            p["status"] = "rejected"
            self.audit("人工", "驳回数据修改", p["where"])
            return self.push(inc)
        if inc["status"] not in ("resolved", "rejected", "closed", "rolled_back") and (inc.get("proposal") or {}).get("type") == "patch":
            # 清洗方案上线会从故障前重算，先改的数据会被重算覆盖
            raise ValueError("先处理清洗方案，再批准数据修改：方案上线会从故障前重算，现在改的数据会被覆盖")
        w = p["where"]
        c = db.conn()
        tag = f"bak_data_{uuid.uuid4().hex[:6]}"
        with c.cursor() as cur:
            cur.execute(f"CREATE TABLE {tag} AS SELECT * FROM dwd_orders WHERE ({w})")
            cur.execute(f"SELECT COUNT(*) n FROM {tag}")
            n = cur.fetchone()["n"]
            if n > config.MAX_DATA_ROWS or n > p["rows"] * 1.2 + 50:
                p["status"] = "refused"
                self.audit("程序", "拒绝执行", f"影响行数由 {p['rows']} 变为 {n}")
                self.push(inc)
                raise ValueError(f"程序拒绝：影响行数由试算的 {p['rows']} 变为 {n}")
            cur.execute("START TRANSACTION")
            try:
                if p["action"] == "move":
                    cur.execute(f"REPLACE INTO quarantine SELECT event_id,'人工要求隔离',invoice,stock_code,quantity,price,order_ts,kts,app_ver FROM {tag}")
                    cur.execute(f"DELETE d FROM dwd_orders d JOIN {tag} t USING(event_id)")
                elif p["field"] in ("quantity", "price"):
                    cur.execute(f"UPDATE dwd_orders d JOIN {tag} t USING(event_id) SET d.{p['field']}=" + p["value"].replace(p["field"], f"t.{p['field']}"))
                    cur.execute(f"UPDATE dwd_orders d JOIN {tag} t USING(event_id) SET d.amount=d.price*d.quantity")
                else:
                    cur.execute(f"UPDATE dwd_orders d JOIN {tag} t USING(event_id) SET d.{p['field']}=%s", (p["value"],))
                # 重算受影响的汇总桶
                cur.execute(f"""REPLACE INTO dws_sales SELECT b.win, COUNT(d.event_id), COUNT(DISTINCT d.invoice), COALESCE(SUM(d.quantity),0), COALESCE(SUM(d.amount),0), COALESCE(SUM(d.price IS NULL),0)
                    FROM (SELECT DISTINCT order_ts - order_ts %% 10000 win FROM {tag} WHERE order_ts < %s) b
                    LEFT JOIN dwd_orders d ON d.order_ts >= b.win AND d.order_ts < b.win+10000 GROUP BY b.win""", (now() - 20_000,))
                cur.execute("COMMIT")
            except Exception:
                cur.execute("ROLLBACK")
                raise
        p["status"] = "done"
        self.audit("程序", "执行数据修改", f"{p['action']} {n} 行，备份在 {tag}")
        self.step(inc, "exec", f"数据修改已执行，共 {n} 行", f"修改前的数据备份在 {tag}")

    # ---------- 页面数据 ----------
    def metrics(self):
        t = now()
        w0 = t - t % B - 30 * B
        rows = {int(r["win"]): r for r in db.q("SELECT * FROM dws_sales WHERE win>=%s", (w0,))}
        dq = {int(r["win"]): r for r in db.q("SELECT win, raw_cnt, uniq_cnt, null_price+null_sku+null_qty+null_ts nulls, late_cnt, bad_price+bad_qty bad, EXP(log_price) pl FROM dq_metrics WHERE win>=%s", (w0,))}
        ser = []
        for w in range(w0, t - t % B, B):
            r, d, tr = rows.get(w), dq.get(w), self.rep.truth_win.get(w)
            ser.append([w, round(float(r["amount"] or 0), 2) if r else None, int(r["line_cnt"]) if r else None,
                        round(tr[1], 2) if tr else None, int(d["raw_cnt"]) if d else None])
        tot = db.one("SELECT COALESCE(SUM(line_cnt),0) c, COALESCE(SUM(amount),0) a FROM dws_sales WHERE win>=%s", (self.session - 60_000,))
        qn = db.one("SELECT COUNT(*) c, COALESCE(SUM(reason<>'取消单'),0) b FROM quarantine")
        latest = db.q("SELECT event_id, invoice, stock_code, quantity, price, amount, country, app_ver, order_ts FROM dwd_orders ORDER BY event_id DESC LIMIT 6")
        dqs = [[w, int(d["raw_cnt"] or 0), int(d["uniq_cnt"] or 0), int(d["nulls"] or 0), int(d["late_cnt"] or 0), int(d["bad"] or 0), round(float(d["pl"] or 0), 3)] for w, d in sorted(dq.items())]
        return dict(dq=dqs, board=self.board(), series=ser, total=int(tot["c"]), amount=float(tot["a"]), quarantine=int(qn["c"]), quarantine_bad=int(qn["b"]), latest=latest,
                    sent=self.rep.sent, fault=self.fault_view())

    def board(self):
        """大屏的国家、商品排行和作业指标。查明细表较重，4 秒算一次。"""
        if time.time() - getattr(self, "_board_ts", 0) < 4:
            return self._board
        self._board_ts = time.time()
        t0 = now() - 300_000
        ct = db.q("SELECT country k, COUNT(*) n, COALESCE(SUM(amount),0) a FROM dwd_orders WHERE kts>=%s GROUP BY country ORDER BY n DESC", (t0,))
        sk = db.q("SELECT stock_code k, SUM(amount) a, COUNT(*) n FROM dwd_orders WHERE kts>=%s AND stock_code IS NOT NULL GROUP BY stock_code ORDER BY a DESC LIMIT 6", (t0,))
        last = db.one("SELECT MAX(kts) m FROM dwd_orders")["m"]
        ck = flink.checkpoints(self.job)
        self._board = dict(countries=[[r["k"], int(r["n"]), round(float(r["a"]), 2)] for r in ct],
                           products=[[r["k"], self.rep.desc(r["k"]), round(float(r["a"] or 0), 2)] for r in sk],
                           lag=max(0, now() - int(last)) if last else None, ckpt=ck,
                           slots=flink.overview(), reasons=[[r["reason"], int(r["n"])] for r in db.q("SELECT reason, COUNT(*) n FROM quarantine GROUP BY reason ORDER BY n DESC LIMIT 4")])
        return self._board

    def fault_view(self):
        f = self.rep.fault
        return dict(name=f["name"], since=self.rep.fault_since) if f else None

    def snapshot(self):
        return dict(phase=self.phase, fault=self.fault_view(), session=self.session, warm=len(self.base), warm_need=WARM, settle=self.settle(), llm=self.agent.llm.mode, model=config.LLM_MODEL,
                    job=dict(id=self.job, state=flink.state(self.job) if self.job else "NONE"), mon=dict(id=self.mon, state=flink.state(self.mon) if self.mon else "NONE"),
                    history=[{k: h[k] for k in ("ts", "ver", "what")} for h in self.history], rate=config.RATE, incident=self.view(self.inc),
                    incidents=[dict(id=i["id"], status=i["status"], title=(i["report"] or {}).get("title") or i["signals"][0]["name"], opened=i["opened"]) for i in self.incidents],
                    presets={k: dict(name=v["name"], hint=v["hint"], hard=bool(v.get("hard"))) for k, v in PRESETS.items()}, ops=OPS, fields=FIELDS)
