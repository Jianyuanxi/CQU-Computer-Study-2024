"""影子回放、验收检查、上线、复查、回滚。全部是确定性程序，不含大模型。"""
import time

from . import config, db, flink

LINE = config.BUCKET


def _pct(x):
    return f"{x * 100:.2f}%"


def run_checks(prefix, t0, t1, fault_win, compare_prod=False, natural_q=0.03):
    """对 [t0,t1) 的产出做验收。prefix='' 查线上，否则查影子表。"""
    T = lambda n: prefix + n
    out = []

    def add(key, name, ok, got, want):
        out.append(dict(key=key, name=name, ok=bool(ok), got=got, want=want))

    led = db.one("SELECT COALESCE(SUM(sent_cnt),0) c, COUNT(*) n FROM source_ledger WHERE win>=%s AND win<%s", (t0, t1))
    d = db.one(f"""SELECT COUNT(*) c, COALESCE(SUM(amount),0) a, SUM(price IS NULL) np, SUM(stock_code IS NULL OR stock_code='') ns,
        SUM(order_ts IS NULL) nt, SUM(quantity IS NULL) nq, SUM(customer_id IS NULL OR customer_id='') nc,
        SUM(ABS(COALESCE(order_ts,0)-kts)>120000) late FROM {T('dwd_orders')} WHERE kts>=%s AND kts<%s""", (t0, t1))
    qn = db.one(f"SELECT COUNT(*) c, SUM(reason<>'取消单') bad FROM {T('quarantine')} WHERE kts>=%s AND kts<%s", (t0, t1))
    n = int(d["c"] or 0)
    total = n + int(qn["c"] or 0)
    gap = (total - int(led["c"])) / max(1, int(led["c"]))
    add("ledger", "条数与上游对账单一致", abs(gap) <= 0.005, f"实收 {total:,} / 申报 {int(led['c']):,}", "差额不超过 0.5%")

    s = db.one(f"SELECT COALESCE(SUM(line_cnt),0) c, COALESCE(SUM(amount),0) a FROM {T('dws_sales')} WHERE win>=%s AND win<%s", (t0, t1))
    dc = abs(int(s["c"]) - n) / max(1, n)
    da = abs(float(s["a"]) - float(d["a"])) / max(1.0, abs(float(d["a"])))
    add("consist", "汇总与明细一致", n > 0 and dc <= 0.005 and da <= 0.005, f"条数差 {_pct(dc)}，金额差 {_pct(da)}", "都不超过 0.5%")

    worst = max([(int(d[k] or 0) / max(1, n), lab) for k, lab in
                 (("np", "单价"), ("ns", "商品编码"), ("nt", "下单时间"), ("nq", "数量"), ("nc", "客户"))])
    add("null", "关键字段不为空", n > 0 and worst[0] <= 0.005, f"最差：{worst[1]} {_pct(worst[0])}", "不超过 0.5%")

    p = db.one(f"""SELECT COUNT(*) c, SUM(d.price<0.1*s.ref_price OR d.price>10*s.ref_price) bad,
        EXP(AVG(LN(d.price/s.ref_price))) g FROM {T('dwd_orders')} d JOIN sku_profile s USING(stock_code)
        WHERE d.kts>=%s AND d.kts<%s AND d.price>0""", (max(t0, fault_win), t1))
    pc, pb, pg = int(p["c"] or 0), int(p["bad"] or 0), float(p["g"] or 0)
    add("price", "单价符合商品历史价格", pc > 0 and pb / pc <= 0.02 and 0.6 <= pg <= 1.8,
        f"平均为历史价的 {pg:.2f} 倍，离谱 {_pct(pb / max(1, pc))}", "0.6～1.8 倍，离谱不超过 2%")

    qx = db.one(f"""SELECT COUNT(*) c, EXP(AVG(LN(d.quantity/GREATEST(s.ref_qty,1)))) g FROM {T('dwd_orders')} d JOIN sku_profile s USING(stock_code)
        WHERE d.kts>=%s AND d.kts<%s AND d.quantity>0""", (max(t0, fault_win), t1))
    qg = float(qx["g"] or 0)
    add("qty", "数量符合商品历史水平", int(qx["c"] or 0) > 0 and 0.25 <= qg <= 5, f"平均为历史量的 {qg:.2f} 倍", "0.25～5 倍")

    lr = int(d["late"] or 0) / max(1, n)
    add("time", "下单时间与到达时间相符", n > 0 and lr <= 0.005, f"偏差超过 2 分钟 {_pct(lr)}", "不超过 0.5%")

    qr = int(qn["bad"] or 0) / max(1, total)
    add("quar", "没有过度隔离", qr <= 0.45, f"隔离 {_pct(qr)}", "不超过 45%")

    if compare_prod:
        h1 = fault_win - LINE
        a = db.one("SELECT COALESCE(SUM(line_cnt),0) c, COALESCE(SUM(amount),0) a FROM dws_sales WHERE win>=%s AND win<%s", (t0, h1))
        b = db.one(f"SELECT COALESCE(SUM(line_cnt),0) c, COALESCE(SUM(amount),0) a FROM {T('dws_sales')} WHERE win>=%s AND win<%s", (t0, h1))
        e = abs(float(a["a"]) - float(b["a"])) / max(1.0, float(a["a"])) + abs(int(a["c"]) - int(b["c"])) / max(1, int(a["c"]))
        add("regress", "故障前的正常数据没被改动", e <= 0.001, f"差异 {_pct(e)}", "不超过 0.1%")
    return out


def series(prefix, t0, t1):
    rows = db.q(f"SELECT win, amount, line_cnt FROM {prefix}dws_sales WHERE win>=%s AND win<%s ORDER BY win", (t0, t1))
    m = {int(r["win"]): r for r in rows}
    return [[w, round(float(m[w]["amount"] or 0), 2) if w in m else 0, int(m[w]["line_cnt"]) if w in m else 0]
            for w in range(int(t0), int(t1), LINE)]


def shadow(run_no, clean_sql, extra, t0, fault_win):
    """独立消费组从 t0 重新读 Kafka，写隔离表，读到提交时刻为止。"""
    prefix = f"sh{run_no}_"
    for t in ("dwd_orders", "dws_sales", "quarantine"):
        db.ex(f"DROP TABLE IF EXISTS {prefix}{t}")
        db.ex(f"CREATE TABLE {prefix}{t} LIKE {t}")
    for old in range(max(0, run_no - 6), run_no - 2):
        for t in ("dwd_orders", "dws_sales", "quarantine"):
            db.ex(f"DROP TABLE IF EXISTS sh{old}_{t}")
    began = time.time()
    t1 = int(time.time() * 1000)
    t1 -= t1 % LINE
    # 对账单在换桶后约 0.1 秒写入，稍等以免少一桶
    time.sleep(1.0)
    ddl, dml, _ = flink.main_job_sql(clean_sql, extra, t0, prefix=prefix, bounded=True, group=f"er-shadow-{run_no}")
    jid = flink.submit(ddl, dml, f"影子验证 {run_no}")
    st = "RUNNING"
    for _ in range(240):
        st = flink.state(jid)
        if st in ("FINISHED", "FAILED", "CANCELED"):
            break
        time.sleep(0.5)
    if st != "FINISHED":
        why = flink.exceptions(jid)
        flink.cancel(jid)
        raise flink.SqlError(f"影子作业{'运行失败' if st == 'FAILED' else '超时'}：{why}")
    checks = run_checks(prefix, t0, t1, fault_win, compare_prod=True)
    return dict(run=run_no, prefix=prefix, job=jid, t0=t0, t1=t1, sec=round(time.time() - began, 1), checks=checks, passed=all(c["ok"] for c in checks),
                prod=series("", t0, t1), shadow=series(prefix, t0, t1))


def backup(tag, t0):
    for t in ("dwd_orders", "quarantine"):
        db.ex(f"DROP TABLE IF EXISTS bak_{tag}_{t}")
        db.ex(f"CREATE TABLE bak_{tag}_{t} AS SELECT * FROM {t} WHERE kts>=%s", (t0,))
    db.ex(f"DROP TABLE IF EXISTS bak_{tag}_dws_sales")
    db.ex(f"CREATE TABLE bak_{tag}_dws_sales AS SELECT * FROM dws_sales")


def wipe(t0, session_start):
    db.ex("DELETE FROM dwd_orders WHERE kts>=%s", (t0,))
    db.ex("DELETE FROM quarantine WHERE kts>=%s", (t0,))
    db.ex("DELETE FROM dws_sales WHERE win>=%s OR win<%s", (t0, session_start - 60_000))


def restore(tag, t0):
    for t in ("dwd_orders", "quarantine"):
        db.ex(f"DELETE FROM {t} WHERE kts>=%s", (t0,))
        db.ex(f"REPLACE INTO {t} SELECT * FROM bak_{tag}_{t}")
    db.ex("DELETE FROM dws_sales")
    db.ex(f"INSERT INTO dws_sales SELECT * FROM bak_{tag}_dws_sales")
