"""脚本模式：不调大模型，按信号给出参考方案。只用来测试验证、审批、回滚这条管道，页面会明示。"""
import json
import uuid

from server import flink

D = flink.DEFAULT_CLEAN
V = "app_ver='{v}'"


def _sql(price="TRY_CAST(price AS DOUBLE)", ots="TRY_CAST(order_ts AS BIGINT)", qty="CAST(quantity AS INT)", bad=None, src="src"):
    b = f" WHEN {bad[0]} THEN '{bad[1]}'" if bad else ""
    return f"""SELECT
  event_id, invoice, stock_code,
  {qty} AS quantity,
  {price} AS price,
  customer_id, country,
  {ots} AS order_ts,
  kts, app_ver,
  CASE WHEN {qty} <= 0 THEN '取消单'{b} END AS bad_reason
FROM {src}"""


FIX = {
    "unit": dict(type="patch", clean_sql=_sql(price="CASE WHEN app_ver='2.4.0' THEN TRY_CAST(price AS DOUBLE)/100 ELSE TRY_CAST(price AS DOUBLE) END")),
    "rename": dict(type="patch", extra_cols=["unit_price"], clean_sql=_sql(price="TRY_CAST(COALESCE(price, unit_price) AS DOUBLE)")),
    "dup": dict(type="patch", clean_sql=_sql(src="(SELECT *, ROW_NUMBER() OVER (PARTITION BY event_id ORDER BY kts) AS rn FROM src) WHERE rn = 1")),
    "tz": dict(type="patch", clean_sql=_sql(ots="CASE WHEN app_ver='2.4.2' THEN TRY_CAST(order_ts AS BIGINT)+28800000 ELSE TRY_CAST(order_ts AS BIGINT) END")),
    "format": dict(type="patch", clean_sql=_sql(price="TRY_CAST(REGEXP_REPLACE(price, '[^0-9.]', '') AS DOUBLE)")),
    "null": dict(type="patch", clean_sql=_sql(bad=("stock_code IS NULL OR stock_code=''", "商品编码缺失"))),
    "poison": dict(type="patch", clean_sql=_sql(qty="TRY_CAST(quantity AS INT)", bad=("TRY_CAST(quantity AS INT) IS NULL", "数量不是数字"))),
    "drop": dict(type="backfill"), "surge": dict(type="no_action"),
}
BAD_FIRST = dict(type="patch", clean_sql=_sql(price="TRY_CAST(price AS DOUBLE)/100"))   # 故意错的：不限定版本，会改坏正常数据


class FakeLLM:
    def _call(self, name, args, text):
        return {"role": "assistant", "content": text, "tool_calls": [{"id": uuid.uuid4().hex[:8], "type": "function",
                "function": {"name": name, "arguments": json.dumps(args, ensure_ascii=False)}}]}

    def chat(self, msgs, tools, ctx):
        if ctx[0] == "ask":
            if msgs[-1]["role"] == "user":
                return self._call("run_sql", {"sql": "SELECT SUM(amount) a, SUM(line_cnt) n FROM dws_sales WHERE win > (SELECT MAX(win)-60000 FROM dws_sales)"}, "")
            return {"role": "assistant", "content": "【脚本模式】最近一分钟的查询结果：" + msgs[-1]["content"]}
        sysm, inc = ctx
        done = [c["function"]["name"] for m in msgs if m.get("tool_calls") for c in m["tool_calls"]]
        k = inc.get("_key") or self._guess({s["key"] for s in inc["signals"]})
        if msgs[-1]["role"] == "user" and inc.get("_chat"):
            return {"role": "assistant", "content": "【脚本模式】没有接大模型，无法对话。"}
        if "job_status" not in done:
            return self._call("job_status", {}, "先确认作业是否正常运行、有没有异常堆栈。")
        if "compare_samples" not in done:
            return self._call("compare_samples", {}, "作业状态解释不了现象，对比故障前后的原始消息，看哪个字段变了。")
        n = done.count("propose_fix")
        if n == 0 and k == "unit":
            return self._call("propose_fix", dict(BAD_FIRST, explain="单价整体除以 100"), "新版本单价约为历史价的 100 倍，先试把单价除以 100。")
        if not (inc["proposal"] and inc["proposal"]["passed"]) and n < 3:
            return self._call("propose_fix", dict(FIX[k], explain="按版本号限定范围修复"), "只处理新版本的数据，旧数据保持不变。")
        if not inc.get("report"):
            return self._call("submit_report", dict(root_cause=k, title="参考诊断（脚本模式）", why="脚本模式按信号匹配的参考方案。", evidence=[s["detail"] for s in inc["signals"]][:4],
                              impact="见影子对比", fix="按方案更新清洗 SQL 并从故障前重算", risk="脚本模式，不代表大模型能力", ticket="请上游核对最近一次发布"), "验证通过，提交报告。")
        return {"role": "assistant", "content": "没有得到可用方案。"}

    def _guess(self, s):
        for k, v in (("job", "poison"), ("bad_qty", "poison"), ("log_price", "unit"), ("bad_price", "format"), ("null_price", "rename"), ("dup", "dup"),
                     ("late", "tz"), ("null_sku", "null"), ("ledger", "drop"), ("volume", "surge")):
            if k in s:
                return v
        return "surge"
