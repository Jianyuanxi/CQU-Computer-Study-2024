#!/usr/bin/env python3
"""实验 7（扩展）：用 WebHDFS REST API 在 Python 里操作 HDFS。

对应综合实验一「Python API 使用」（课程用 pyhdfs，它底层就是 WebHDFS），
这里只用标准库 urllib，直接看清每个 HTTP 请求。
"""
import json
import urllib.request

BASE = "http://localhost:9870/webhdfs/v1"
USER = "user.name=root"
DIR = "/exp/webhdfs"


def call(method, path, op, data=None, **params):
    query = "&".join([f"op={op}", USER] + [f"{k}={v}" for k, v in params.items()])
    url = f"{BASE}{path}?{query}"
    print(f"\n>>> {method} {url}")
    req = urllib.request.Request(url, data=data, method=method)
    if data is not None:
        req.add_header("Content-Type", "application/octet-stream")
    # CREATE/OPEN 时 NameNode 返回 307 重定向到 DataNode，urllib 对 GET 自动跟随
    with urllib.request.urlopen(req) as resp:
        body = resp.read()
        print(f"<<< HTTP {resp.status}")
        return body


def put_file(path, text):
    # 写文件两步走：先问 NameNode 要 DataNode 地址，再把数据发给 DataNode
    req = urllib.request.Request(f"{BASE}{path}?op=CREATE&{USER}&overwrite=true", method="PUT")
    opener = urllib.request.build_opener(NoRedirect)
    try:
        opener.open(req)
    except urllib.error.HTTPError as e:
        location = e.headers["Location"]
        print(f"\n>>> PUT {BASE}{path}?op=CREATE  →  HTTP {e.code}，重定向到 DataNode：\n    {location}")
        req2 = urllib.request.Request(location, data=text.encode(), method="PUT")
        with urllib.request.urlopen(req2) as resp:
            print(f"<<< HTTP {resp.status}（201 表示已创建）")


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


call("DELETE", DIR, "DELETE", recursive="true")
call("PUT", DIR, "MKDIRS")
put_file(f"{DIR}/hello.txt", "hello webhdfs\nhello hadoop\n")
print(call("GET", f"{DIR}/hello.txt", "OPEN").decode())

status = json.loads(call("GET", f"{DIR}/hello.txt", "GETFILESTATUS"))["FileStatus"]
print(json.dumps({k: status[k] for k in ("type", "length", "replication", "blockSize", "owner")}, ensure_ascii=False))

call("PUT", f"{DIR}/hello.txt", "RENAME", destination=f"{DIR}/hello-renamed.txt")
listing = json.loads(call("GET", DIR, "LISTSTATUS"))["FileStatuses"]["FileStatus"]
print("目录内容：", [f["pathSuffix"] for f in listing])

summary = json.loads(call("GET", "/", "GETCONTENTSUMMARY"))["ContentSummary"]
print(f"整个 HDFS：目录 {summary['directoryCount']} 个，文件 {summary['fileCount']} 个，占用 {summary['length'] / 1024 / 1024:.1f} MB")
