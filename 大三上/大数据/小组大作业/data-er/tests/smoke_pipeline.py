"""冒烟：建主题 → 重放 → 两个 Flink 作业 → 看 MySQL 有没有数、和标准答案差多少。"""
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from server import db, flink
from server.replayer import Replayer

for j in flink.jobs():
    if j["state"] in ("RUNNING", "RESTARTING", "CREATED"):
        flink.cancel(j["jid"])
for t in "dwd_orders dws_sales quarantine dq_metrics source_ledger upstream_changes".split():
    db.ex(f"TRUNCATE {t}")
r = Replayer(None)
r.ensure_topic()
t0 = int(time.time() * 1000)
r.start()
t = time.time()
m = flink.submit(*flink.monitor_job_sql(t0))
print("monitor", m, round(time.time() - t, 1))
t = time.time()
j = flink.submit(*flink.main_job_sql(flink.DEFAULT_CLEAN, [], t0))
print("main", j, round(time.time() - t, 1))
for _ in range(4):
    time.sleep(10)
    print(flink.state(m), flink.state(j), db.one("SELECT COUNT(*) c, SUM(amount) a FROM dwd_orders"), db.one("SELECT COUNT(*) c FROM dq_metrics"), r.sent)
if flink.state(j) != "RUNNING":
    print(flink.exceptions(j))
for x in db.q("SELECT * FROM dq_metrics ORDER BY win DESC LIMIT 4"):
    print(x)
print(db.q("SELECT * FROM source_ledger ORDER BY win DESC LIMIT 3"), db.q("SELECT * FROM dws_sales ORDER BY win DESC LIMIT 3"))
w = int(time.time() * 1000)
w -= w % 10000
print(r.score(w - 30000, w - 10000))
t = time.time()
print("savepoint", flink.stop_with_savepoint(j), round(time.time() - t, 1))
r.stop()
flink.cancel(m)
