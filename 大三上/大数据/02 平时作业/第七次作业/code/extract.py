"""从拷出的日志里整理结果：python extract.py <日志目录> <reviews_20.txt> <输出目录>
产出 parsed.json（每条评论的评分、原因、耗时、是否调用工具）和两张终端图的文本。"""
import ast
import collections
import datetime as dt
import json
import pathlib
import sys

logdir, reviews_path, outdir = map(pathlib.Path, sys.argv[1:4])
out_lines = [l for l in next(logdir.glob("*taskexecutor*.out")).read_text("utf-8").splitlines()
             if l.startswith("{")]
results = [ast.literal_eval(l) for l in out_lines]
reviews = [json.loads(l) for l in reviews_path.read_text("utf-8").splitlines()]

trace = [json.loads(l) for l in next(logdir.glob("*trace-log.log")).read_text("utf-8").splitlines() if l.strip()]
cnt = collections.Counter(t["entityName"] for t in trace)
runs = collections.defaultdict(dict)
for t in trace:
    ts = dt.datetime.fromisoformat(t["timestamp"].replace("Z", "+00:00")[:26] + "+00:00")
    r = runs[t["inputRunId"]]
    r.setdefault("key", t.get("businessKey"))
    r.setdefault("first", ts)
    r["last"] = ts
    r.setdefault("events", []).append(t["entityName"])
lat = [(r["last"] - r["first"]).total_seconds() for r in runs.values() if "_output_event" in r["events"]]
tool_runs = [r["key"] for r in runs.values() if any("tool" in e for e in r["events"])]

# 输出与输入按顺序对应（并行度 1，按 key 分区但同 key 内有序；用 id+顺序匹配）
pending = collections.defaultdict(list)
for i, rv in enumerate(reviews):
    pending[rv["id"]].append(i)
rows = []
for res in results:
    idx = pending[res["id"]].pop(0) if pending[res["id"]] else None
    rows.append({"idx": idx, "id": res["id"], "score": res["score"], "reasons": res["reasons"],
                 "review": reviews[idx]["review"] if idx is not None else ""})

json.dump({"rows": rows, "events": dict(cnt), "latency": lat, "tool_runs": tool_runs},
          open(outdir / "parsed.json", "w", encoding="utf-8"), ensure_ascii=False, indent=1)

# 图 6：输出结果文本
(outdir / "out.txt").write_text("$ grep score log/flink--taskexecutor-0-*.out\n" + "\n".join(
    l[:118] for l in out_lines) + "\n", encoding="utf-8")
# 图 5：跟踪日志事件统计 + 一条链路
done = [r for r in runs.values() if "_output_event" in r["events"]]
sample = next((r for r in done if any("tool" in e for e in r["events"])), done[0])  # 优先展示带工具调用的链路
lines = ["$ grep -o entityName trace-log.log | sort | uniq -c   # 事件统计"]
lines += [f"{v:6d} {k}" for k, v in sorted(cnt.items(), key=lambda x: -x[1])]
lines += ["", f"== 评论 {sample['key']} 的事件链路（按时间）"]
for t in trace:
    if t.get("businessKey") == sample["key"] and t["inputRunId"] in [k for k, v in runs.items() if v is sample]:
        md = t.get("entityMetadata", {})
        lines.append(f"{t['timestamp'][11:23]}  {t['entityName']:<26} <- {md.get('upstreamActionName', '-')}")
(outdir / "trace.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
print(len(rows), "results;", dict(cnt), "; latency avg %.1fs" % (sum(lat) / len(lat)), "; tools:", tool_runs)
