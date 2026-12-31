"""统计跟踪日志里每条评论的工具调用次数和是否有输出。用法：python tool_stat.py <trace-log 文件>"""
import collections
import json
import sys

runs = collections.defaultdict(lambda: collections.Counter())
keys = {}
for line in open(sys.argv[1], encoding="utf-8"):
    if not line.strip():
        continue
    t = json.loads(line)
    runs[t["inputRunId"]][t["entityName"]] += 1
    keys[t["inputRunId"]] = t.get("businessKey")
for rid, c in runs.items():
    if c["_tool_request_event"] or not c["_output_event"]:
        print(keys[rid], "tool_requests=%d" % c["_tool_request_event"],
              "chat_responses=%d" % c["_chat_response_event"], "output=%d" % c["_output_event"])
