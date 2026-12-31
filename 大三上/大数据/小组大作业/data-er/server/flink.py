"""Flink 交互：SQL 模板、提交、状态、停止。

安全边界：Agent 只能改两处——源表的附加字段名、clean 视图的一条 SELECT。
输出表、写哪张表、从哪里开始读，全部由程序拼接，Agent 写不到。
"""
import re
import time

import requests

from . import config

S = requests.Session()
S.trust_env = False     # 本机请求不走系统代理

BASE_COLS = ["event_id", "invoice", "stock_code", "description", "quantity", "price",
             "customer_id", "country", "order_ts", "app_ver"]

DEFAULT_CLEAN = """SELECT
  event_id, invoice, stock_code,
  CAST(quantity AS INT)      AS quantity,
  TRY_CAST(price AS DOUBLE)  AS price,
  customer_id, country,
  TRY_CAST(order_ts AS BIGINT) AS order_ts,
  kts, app_ver,
  CASE WHEN CAST(quantity AS INT) <= 0 THEN '取消单' END AS bad_reason
FROM src"""

CLEAN_OUT = ["event_id", "invoice", "stock_code", "quantity", "price", "customer_id", "country",
             "order_ts", "kts", "app_ver", "bad_reason"]

_FORBID = re.compile(r"\b(insert|update|delete|drop|alter|create|truncate|execute|statement|set|reset|use|load|call|begin|end\s*;|into)\b", re.I)


class SqlError(Exception):
    pass


def validate_patch(clean_sql, extra_cols):
    """程序侧的硬校验，任何一条不过都不会提交到 Flink。"""
    s = clean_sql.strip().rstrip(";").strip()
    bare = re.sub(r"'(?:[^']|'')*'", "''", s)
    bare = re.sub(r"--[^\n]*", " ", bare)
    bare = re.sub(r"/\*.*?\*/", " ", bare, flags=re.S)
    if ";" in bare:
        raise SqlError("clean_sql 只能是一条语句")
    if not re.match(r"^select\b", bare.strip(), re.I):
        raise SqlError("clean_sql 必须以 SELECT 开头")
    # “CASE … END” 合法，其余写操作关键字一律拒绝
    m = _FORBID.search(bare)
    if m:
        raise SqlError(f"clean_sql 含有不允许的关键字：{m.group(0)}")
    bare = re.sub(r"\b(trim|substring|extract|overlay|position)\s*\([^()]*\)", " ", bare, flags=re.I)   # TRIM(x FROM y) 里的 FROM 不是表
    for m in re.finditer(r"\b(?:from|join)\s+([`\w.]+)", bare, re.I):
        if m.group(1).strip("`").lower() != "src":
            raise SqlError(f"clean_sql 只能读取 src，不能读取 {m.group(1)}")
    for c in extra_cols:
        if not re.match(r"^[a-z][a-z0-9_]{0,30}$", c) or c in BASE_COLS + ["kts", "src", "kts_raw"]:
            raise SqlError(f"附加字段名不合法：{c}")
    if len(extra_cols) > 6:
        raise SqlError("附加字段最多 6 个")
    return s


def _src(extra, start_ms, bounded, group):
    cols = ",\n  ".join(f"`{c}` STRING" for c in BASE_COLS + list(extra))
    start = (f"'scan.startup.mode'='timestamp','scan.startup.timestamp-millis'='{int(start_ms)}'")
    end = ",'scan.bounded.mode'='latest-offset'" if bounded else ""
    return f"""CREATE TEMPORARY TABLE src (
  {cols},
  `kts_raw` TIMESTAMP_LTZ(3) METADATA FROM 'timestamp' VIRTUAL,
  `kts` AS CAST(TIMESTAMPDIFF(SECOND, TO_TIMESTAMP_LTZ(0,3), `kts_raw`) AS BIGINT) * 1000
) WITH ('connector'='kafka','topic'='{config.TOPIC}','properties.bootstrap.servers'='kafka:9092',
  'properties.group.id'='{group}',{start}{end},
  'format'='json','json.ignore-parse-errors'='true')"""


def _sink(name, table, cols, pk, buf=500):
    body = ", ".join(f"`{c}` {t}" for c, t in cols)
    return f"""CREATE TEMPORARY TABLE {name} ({body}, PRIMARY KEY (`{pk}`) NOT ENFORCED) WITH (
  'connector'='jdbc','url'='jdbc:mysql://mysql:3306/er?rewriteBatchedStatements=true&useSSL=false&allowPublicKeyRetrieval=true&characterEncoding=utf8',
  'table-name'='{table}','username'='flink','password'='flink_local',
  'sink.buffer-flush.max-rows'='{buf}','sink.buffer-flush.interval'='1s','sink.max-retries'='3')"""


DWD = [("event_id", "STRING"), ("invoice", "STRING"), ("stock_code", "STRING"), ("quantity", "INT"), ("price", "DOUBLE"),
       ("amount", "DOUBLE"), ("customer_id", "STRING"), ("country", "STRING"), ("order_ts", "BIGINT"), ("kts", "BIGINT"), ("app_ver", "STRING")]
DWS = [("win", "BIGINT"), ("line_cnt", "BIGINT"), ("order_cnt", "BIGINT"), ("units", "BIGINT"), ("amount", "DOUBLE"), ("null_price", "BIGINT")]
QUA = [("event_id", "STRING"), ("reason", "STRING"), ("invoice", "STRING"), ("stock_code", "STRING"), ("quantity", "STRING"),
       ("price", "STRING"), ("order_ts", "STRING"), ("kts", "BIGINT"), ("app_ver", "STRING")]
DQ = [(c, "BIGINT") for c in ("win raw_cnt uniq_cnt null_price null_qty null_sku null_customer null_ts bad_price bad_qty").split()] + \
     [("log_price", "DOUBLE"), ("log_qty", "DOUBLE"), ("late_cnt", "BIGINT")]


def main_job_sql(clean_sql, extra, start_ms, prefix="", bounded=False, group="er-prod", name="订单实时数仓"):
    cl = ", ".join(f"`{c}`" for c in CLEAN_OUT)
    ddl = [
        _src(extra, start_ms, bounded, group),
        f"CREATE TEMPORARY VIEW clean AS SELECT {cl} FROM ({clean_sql})",
        _sink("k_dwd", prefix + "dwd_orders", DWD, "event_id"),
        _sink("k_dws", prefix + "dws_sales", DWS, "win"),
        _sink("k_qua", prefix + "quarantine", QUA, "event_id"),
    ]
    dml = """EXECUTE STATEMENT SET BEGIN
INSERT INTO k_dwd SELECT event_id, invoice, stock_code, CAST(quantity AS INT), CAST(price AS DOUBLE), CAST(price AS DOUBLE)*CAST(quantity AS INT),
  customer_id, country, CAST(order_ts AS BIGINT), kts, app_ver FROM clean WHERE bad_reason IS NULL AND event_id IS NOT NULL;
INSERT INTO k_dws SELECT win, COUNT(*), COUNT(DISTINCT invoice), SUM(CAST(quantity AS BIGINT)), SUM(CAST(price AS DOUBLE)*CAST(quantity AS INT)),
  SUM(CASE WHEN price IS NULL THEN 1 ELSE 0 END)
  FROM (SELECT CAST(order_ts AS BIGINT) - MOD(CAST(order_ts AS BIGINT), 10000) AS win, invoice, quantity, price FROM clean
        WHERE bad_reason IS NULL AND order_ts IS NOT NULL AND event_id IS NOT NULL) GROUP BY win;
INSERT INTO k_qua SELECT event_id, SUBSTRING(CAST(bad_reason AS STRING),1,100), invoice, stock_code, CAST(quantity AS STRING), CAST(price AS STRING),
  CAST(order_ts AS STRING), kts, app_ver FROM clean WHERE bad_reason IS NOT NULL AND event_id IS NOT NULL;
END"""
    return ddl, dml, name


def monitor_job_sql(start_ms):
    ddl = [_src([], start_ms, False, "er-monitor"), _sink("k_dq", "dq_metrics", DQ, "win")]
    dml = """INSERT INTO k_dq SELECT kts - MOD(kts, 10000), COUNT(*), COUNT(DISTINCT event_id),
  SUM(CASE WHEN price IS NULL OR price='' THEN 1 ELSE 0 END), SUM(CASE WHEN quantity IS NULL OR quantity='' THEN 1 ELSE 0 END),
  SUM(CASE WHEN stock_code IS NULL OR stock_code='' THEN 1 ELSE 0 END), SUM(CASE WHEN customer_id IS NULL OR customer_id='' THEN 1 ELSE 0 END),
  SUM(CASE WHEN order_ts IS NULL OR order_ts='' THEN 1 ELSE 0 END),
  SUM(CASE WHEN price IS NOT NULL AND price<>'' AND TRY_CAST(price AS DOUBLE) IS NULL THEN 1 ELSE 0 END),
  SUM(CASE WHEN quantity IS NOT NULL AND quantity<>'' AND TRY_CAST(quantity AS INT) IS NULL THEN 1 ELSE 0 END),
  AVG(CASE WHEN TRY_CAST(price AS DOUBLE) > 0 THEN LN(TRY_CAST(price AS DOUBLE)) END),
  AVG(CASE WHEN TRY_CAST(quantity AS INT) > 0 THEN LN(TRY_CAST(quantity AS DOUBLE)) END),
  SUM(CASE WHEN ABS(TRY_CAST(order_ts AS BIGINT) - kts) > 120000 THEN 1 ELSE 0 END)
FROM src GROUP BY kts - MOD(kts, 10000)"""
    return ddl, dml, "质量监测"


# ---------- SQL Gateway ----------
def _gw(method, path, **kw):
    r = S.request(method, config.GATEWAY + path, timeout=60, **kw)
    if r.status_code >= 400:
        raise SqlError(_short(r.text))
    return r.json()


def _short(t):
    t = t.encode().decode("unicode_escape", "ignore") if "\\n" in t else t
    causes = re.findall(r"(?:Caused by: |ValidationException: |SqlParserException: |TableException: )([^\n]+)", t)
    return (" | ".join(dict.fromkeys(c.strip() for c in causes[-3:])) or t)[:700]


def _run(session, sql, conf=None, want_job=False):
    op = _gw("POST", f"/v1/sessions/{session}/statements", json={"statement": sql, "executionConfig": conf or {}})["operationHandle"]
    for _ in range(240):
        st = _gw("GET", f"/v1/sessions/{session}/operations/{op}/status")["status"]
        if st in ("FINISHED", "ERROR", "CANCELED"):
            break
        time.sleep(0.25)
    res = _gw("GET", f"/v1/sessions/{session}/operations/{op}/result/0")   # ERROR 时这里会带出原因
    if st == "ERROR":
        raise SqlError("提交失败")
    return res.get("jobID")


def submit(ddl, dml, name, savepoint=None):
    sid = _gw("POST", "/v1/sessions", json={})["sessionHandle"]
    try:
        conf = {"pipeline.name": name, "table.exec.sink.upsert-materialize": "NONE", "table.exec.mini-batch.enabled": "true",
                "table.exec.mini-batch.allow-latency": "1s", "table.exec.mini-batch.size": "2000", "table.exec.state.ttl": "2h"}
        if savepoint:
            conf["execution.savepoint.path"] = savepoint
        for k, v in conf.items():
            _run(sid, f"SET '{k}'='{v}'")
        for d in ddl:
            _run(sid, d)
        return _run(sid, dml, want_job=True)
    finally:
        try:
            _gw("DELETE", f"/v1/sessions/{sid}")
        except Exception:
            pass


# ---------- REST ----------
def job(jid):
    r = S.get(f"{config.FLINK}/jobs/{jid}", timeout=10)
    return r.json() if r.ok else {"state": "UNKNOWN"}


def state(jid):
    try:
        return job(jid).get("state", "UNKNOWN") if jid else "NONE"
    except Exception:
        return "UNREACHABLE"


def checkpoints(jid):
    """检查点次数和最近一次用时（毫秒）。"""
    try:
        r = S.get(f"{config.FLINK}/jobs/{jid}/checkpoints", timeout=3).json()
        c = (r.get("latest") or {}).get("completed") or {}
        return dict(n=r["counts"]["completed"], ms=c.get("end_to_end_duration"), size=c.get("state_size"))
    except Exception:
        return None


def exceptions(jid):
    r = S.get(f"{config.FLINK}/jobs/{jid}/exceptions?maxExceptions=3", timeout=10)
    if not r.ok:
        return ""
    e = (r.json().get("exceptionHistory") or {}).get("entries") or []
    txt = e[0].get("stacktrace", "") if e else r.json().get("root-exception", "") or ""
    keep = [l for l in txt.splitlines() if l.startswith("Caused by") or "Exception" in l.split(":")[0]]
    return "\n".join(dict.fromkeys(keep))[:1200]


def jobs():
    r = S.get(f"{config.FLINK}/jobs/overview", timeout=10)
    return r.json().get("jobs", []) if r.ok else []


def cancel(jid):
    if jid:
        S.patch(f"{config.FLINK}/jobs/{jid}?mode=cancel", timeout=10)
        for _ in range(40):
            if state(jid) not in ("RUNNING", "CANCELLING", "RESTARTING", "CREATED", "FAILING"):
                return
            time.sleep(0.25)


def stop_with_savepoint(jid):
    """停旧作业并留 savepoint（只用于回滚旧作业）。作业已失败时返回 None。"""
    if state(jid) != "RUNNING":
        cancel(jid)
        return None
    r = S.post(f"{config.FLINK}/jobs/{jid}/stop", json={"drain": False, "targetDirectory": "file:///flink-state/savepoints"}, timeout=20)
    if not r.ok:
        cancel(jid)
        return None
    rid = r.json()["request-id"]
    for _ in range(80):
        j = S.get(f"{config.FLINK}/jobs/{jid}/savepoints/{rid}", timeout=10).json()
        if j["status"]["id"] == "COMPLETED":
            loc = j.get("operation", {}).get("location")
            if not loc:
                cancel(jid)
            return loc
        time.sleep(0.25)
    cancel(jid)
    return None


def overview():
    try:
        return S.get(f"{config.FLINK}/overview", timeout=5).json()
    except Exception:
        return {}
