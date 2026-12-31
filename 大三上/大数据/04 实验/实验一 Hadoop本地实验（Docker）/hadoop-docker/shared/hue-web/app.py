#!/usr/bin/env python3
"""简易 Hadoop 管理界面（类 Hue）：HDFS 浏览/上传/下载，提交 MapReduce，查看/终止 YARN 作业。

所有外部命令都用参数列表调用 subprocess，不经过 shell，路径和参数不会被当成命令注入。
"""
import json
import os
import posixpath
import re
import subprocess
import tempfile
import urllib.request
from datetime import datetime

from flask import Flask, Response, abort, redirect, render_template_string, request, url_for

app = Flask(__name__)
app.config["MAX_CONTENT_LENGTH"] = 512 * 1024 * 1024

HADOOP = "/opt/hadoop/share/hadoop"
EXAMPLES_JAR = f"{HADOOP}/mapreduce/hadoop-mapreduce-examples-3.3.6.jar"
STREAMING_JAR = f"{HADOOP}/tools/lib/hadoop-streaming-3.3.6.jar"
RM_API = "http://localhost:8088/ws/v1/cluster"
NN_JMX = "http://localhost:9870/jmx"
APP_ID = re.compile(r"^application_\d+_\d+$")


def sh(args, timeout=60):
    p = subprocess.run(args, capture_output=True, text=True, timeout=timeout)
    return p.returncode, p.stdout, p.stderr


def get_json(url):
    with urllib.request.urlopen(url, timeout=10) as r:
        return json.load(r)


def hdfs_path(p):
    # 规范化成绝对路径，去掉 .. 之类的写法
    return posixpath.normpath("/" + (p or "/").lstrip("/"))


def human(n):
    n = float(n)
    for unit in ("B", "KB", "MB", "GB", "TB"):
        if n < 1024:
            return f"{n:.0f} {unit}" if unit == "B" else f"{n:.1f} {unit}"
        n /= 1024
    return f"{n:.1f} PB"


LAYOUT = """<!doctype html><html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>Hadoop 管理台</title>
<style>
:root{--bg:#f6f7f9;--card:#fff;--fg:#1f2328;--mute:#656d76;--line:#d0d7de;--acc:#0b6bcb;--ok:#1a7f37;--bad:#cf222e}
*{box-sizing:border-box}body{margin:0;font:14px/1.6 system-ui,"Microsoft YaHei",sans-serif;background:var(--bg);color:var(--fg)}
header{background:#24292f;color:#fff;padding:10px 24px;display:flex;gap:24px;align-items:center;flex-wrap:wrap}
header b{font-size:16px}header a{color:#d0d7de;text-decoration:none}header a.on,header a:hover{color:#fff}
main{max-width:1100px;margin:20px auto;padding:0 16px}
.card{background:var(--card);border:1px solid var(--line);border-radius:8px;padding:16px 20px;margin-bottom:16px}
h2{font-size:16px;margin:0 0 12px}table{width:100%;border-collapse:collapse}
th,td{text-align:left;padding:6px 8px;border-bottom:1px solid var(--line);vertical-align:top}th{color:var(--mute);font-weight:500}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(160px,1fr));gap:12px}
.stat{border:1px solid var(--line);border-radius:6px;padding:10px 14px}.stat div{color:var(--mute);font-size:12px}.stat b{font-size:20px}
a{color:var(--acc)}input,select,button{font:inherit;padding:5px 8px;border:1px solid var(--line);border-radius:6px}
button{background:var(--acc);color:#fff;border-color:var(--acc);cursor:pointer}button.danger{background:var(--bad);border-color:var(--bad)}
form.inline{display:inline}pre{background:#0d1117;color:#e6edf3;padding:12px;border-radius:6px;overflow:auto;max-height:520px;white-space:pre-wrap}
.ok{color:var(--ok)}.bad{color:var(--bad)}.mute{color:var(--mute)}.row{display:flex;gap:8px;flex-wrap:wrap;align-items:center;margin:8px 0}
</style></head><body>
<header><b>Hadoop 管理台</b>
<a href="/" class="{{ 'on' if nav=='home' }}">概览</a><a href="/hdfs" class="{{ 'on' if nav=='hdfs' }}">HDFS 文件</a>
<a href="/submit" class="{{ 'on' if nav=='submit' }}">提交作业</a><a href="/jobs" class="{{ 'on' if nav=='jobs' }}">作业列表</a>
<span class="mute" style="margin-left:auto">原生界面：<a href="http://localhost:9870" target="_blank">HDFS</a> ·
<a href="http://localhost:8088" target="_blank">YARN</a> · <a href="http://localhost:19888" target="_blank">JobHistory</a></span></header>
<main>{% if msg %}<div class="card {{ 'bad' if err else 'ok' }}">{{ msg }}</div>{% endif %}{{ body|safe }}</main></body></html>"""


def page(nav, body, msg=None, err=False):
    return render_template_string(LAYOUT, nav=nav, body=body, msg=msg or request.args.get("msg"),
                                  err=err or request.args.get("err") == "1")


def frag(tpl, **kw):
    return render_template_string(tpl, **kw)


# ---------------- 概览 ----------------
@app.route("/")
def home():
    try:
        m = get_json(f"{RM_API}/metrics")["clusterMetrics"]
        fs = get_json(f"{NN_JMX}?qry=Hadoop:service=NameNode,name=FSNamesystemState")["beans"][0]
        info = get_json(f"{NN_JMX}?qry=Hadoop:service=NameNode,name=NameNodeInfo")["beans"][0]
    except Exception as e:  # 服务还没起来时给出可读提示
        return page("home", "", f"读取集群状态失败：{e}", True)
    _, jps, _ = sh(["jps"])
    procs = sorted(l.split()[1] for l in jps.splitlines() if len(l.split()) == 2 and l.split()[1] != "Jps")
    body = frag("""
<div class="card"><h2>HDFS</h2><div class="grid">
<div class="stat"><div>总容量</div><b>{{ human(fs.CapacityTotal) }}</b></div>
<div class="stat"><div>已用</div><b>{{ human(fs.CapacityUsed) }}</b></div>
<div class="stat"><div>剩余</div><b>{{ human(fs.CapacityRemaining) }}</b></div>
<div class="stat"><div>文件+目录数</div><b>{{ fs.FilesTotal }}</b></div>
<div class="stat"><div>块数</div><b>{{ fs.BlocksTotal }}</b></div>
<div class="stat"><div>存活 DataNode</div><b>{{ fs.NumLiveDataNodes }}</b></div>
</div><p class="mute">版本 {{ info.Version.split(',')[0] }} · 安全模式：{{ info.Safemode or '关闭' }}</p></div>
<div class="card"><h2>YARN</h2><div class="grid">
<div class="stat"><div>活跃节点</div><b>{{ m.activeNodes }}</b></div>
<div class="stat"><div>内存 已用/总量</div><b>{{ m.allocatedMB }}/{{ m.totalMB }} MB</b></div>
<div class="stat"><div>vCore 已用/总量</div><b>{{ m.allocatedVirtualCores }}/{{ m.totalVirtualCores }}</b></div>
<div class="stat"><div>运行中作业</div><b>{{ m.appsRunning }}</b></div>
<div class="stat"><div>已完成作业</div><b>{{ m.appsCompleted }}</b></div>
<div class="stat"><div>失败/被杀</div><b>{{ m.appsFailed }}/{{ m.appsKilled }}</b></div>
</div></div>
<div class="card"><h2>守护进程（jps）</h2>{% for p in procs %}<span class="ok">● {{ p }}</span>&nbsp;&nbsp; {% endfor %}</div>
""", fs=fs, m=m, info=info, procs=procs, human=human)
    return page("home", body)


# ---------------- HDFS ----------------
def ls(path):
    data = get_json(f"http://localhost:9870/webhdfs/v1{urllib.request.quote(path)}?op=LISTSTATUS&user.name=root")
    items = data["FileStatuses"]["FileStatus"]
    items.sort(key=lambda f: (f["type"] != "DIRECTORY", f["pathSuffix"]))
    for f in items:
        f["full"] = posixpath.join(path, f["pathSuffix"])
        f["size"] = human(f["length"]) if f["type"] == "FILE" else "-"
        f["mtime"] = datetime.fromtimestamp(f["modificationTime"] / 1000).strftime("%Y-%m-%d %H:%M")
    return items


@app.route("/hdfs")
def hdfs_browse():
    path = hdfs_path(request.args.get("path"))
    try:
        items = ls(path)
    except Exception as e:
        return page("hdfs", "", f"无法列出 {path}：{e}", True)
    crumbs, acc = [("/", "/")], ""
    for part in [p for p in path.split("/") if p]:
        acc += "/" + part
        crumbs.append((part, acc))
    body = frag("""
<div class="card"><h2>{% for name, p in crumbs %}<a href="/hdfs?path={{ p|urlencode }}">{{ name }}</a>{% if not loop.first and not loop.last %} / {% elif loop.first and not loop.last %} {% endif %}{% endfor %}</h2>
<div class="row">
<form method="post" action="/hdfs/mkdir" class="inline"><input type="hidden" name="path" value="{{ path }}">
<input name="name" placeholder="新目录名" required><button>新建目录</button></form>
<form method="post" action="/hdfs/upload" enctype="multipart/form-data" class="inline"><input type="hidden" name="path" value="{{ path }}">
<input type="file" name="file" required><button>上传到此目录</button></form></div>
<table><tr><th>名称</th><th>大小</th><th>副本</th><th>权限</th><th>修改时间</th><th>操作</th></tr>
{% if path != '/' %}<tr><td colspan="6"><a href="/hdfs?path={{ parent|urlencode }}">⬆ 上一级</a></td></tr>{% endif %}
{% for f in items %}<tr>
<td>{% if f.type == 'DIRECTORY' %}📁 <a href="/hdfs?path={{ f.full|urlencode }}">{{ f.pathSuffix }}</a>{% else %}📄 <a href="/hdfs/view?path={{ f.full|urlencode }}">{{ f.pathSuffix }}</a>{% endif %}</td>
<td>{{ f.size }}</td><td>{{ f.replication or '-' }}</td><td>{{ f.permission }}</td><td>{{ f.mtime }}</td>
<td>{% if f.type == 'FILE' %}<a href="/hdfs/download?path={{ f.full|urlencode }}">下载</a> {% endif %}
<form method="post" action="/hdfs/delete" class="inline" onsubmit="return confirm('确定删除 {{ f.full }}？')">
<input type="hidden" name="path" value="{{ f.full }}"><button class="danger">删除</button></form></td></tr>
{% else %}<tr><td colspan="6" class="mute">空目录</td></tr>{% endfor %}</table></div>
""", path=path, items=items, crumbs=crumbs, parent=posixpath.dirname(path))
    return page("hdfs", body)


@app.route("/hdfs/view")
def hdfs_view():
    path = hdfs_path(request.args.get("path"))
    rc, out, errtxt = sh(["hdfs", "dfs", "-head", path])  # 只读前 1 KB，避免大文件撑爆页面
    if rc:
        return page("hdfs", "", errtxt.strip(), True)
    body = frag("""<div class="card"><h2>{{ path }}（前 1 KB）</h2>
<div class="row"><a href="/hdfs?path={{ parent|urlencode }}">返回目录</a> · <a href="/hdfs/download?path={{ path|urlencode }}">下载完整文件</a></div>
<pre>{{ out }}</pre></div>""", path=path, out=out, parent=posixpath.dirname(path))
    return page("hdfs", body)


@app.route("/hdfs/download")
def hdfs_download():
    path = hdfs_path(request.args.get("path"))
    proc = subprocess.Popen(["hdfs", "dfs", "-cat", path], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    name = urllib.request.quote(posixpath.basename(path))
    return Response(iter(lambda: proc.stdout.read(65536), b""), mimetype="application/octet-stream",
                    headers={"Content-Disposition": f"attachment; filename*=UTF-8''{name}"})


def back(path, msg, err=False):
    msg = (msg.strip().splitlines() or [""])[0]  # hdfs 出错时会附带整页 usage，只留第一行
    return redirect(url_for("hdfs_browse", path=path, msg=msg, err="1" if err else None))


@app.post("/hdfs/mkdir")
def hdfs_mkdir():
    parent = hdfs_path(request.form["path"])
    name = request.form["name"].strip().strip("/")
    if not name or "/" in name or name in (".", ".."):
        return back(parent, "目录名不合法", True)
    rc, _, e = sh(["hdfs", "dfs", "-mkdir", "-p", posixpath.join(parent, name)])
    return back(parent, e.strip() if rc else f"已创建目录 {name}", bool(rc))


@app.post("/hdfs/upload")
def hdfs_upload():
    parent = hdfs_path(request.form["path"])
    f = request.files.get("file")
    name = posixpath.basename((f.filename or "").replace("\\", "/")) if f else ""
    if not name:
        return back(parent, "没有选择文件", True)
    with tempfile.NamedTemporaryFile(delete=False) as tmp:
        f.save(tmp)
    try:
        rc, _, e = sh(["hdfs", "dfs", "-put", "-f", tmp.name, posixpath.join(parent, name)], timeout=600)
    finally:
        os.unlink(tmp.name)
    return back(parent, e.strip() if rc else f"已上传 {name}", bool(rc))


@app.post("/hdfs/delete")
def hdfs_delete():
    path = hdfs_path(request.form["path"])
    if path == "/":
        return back("/", "不能删除根目录", True)
    rc, _, e = sh(["hdfs", "dfs", "-rm", "-r", "-skipTrash", path])
    return back(posixpath.dirname(path), e.strip() if rc else f"已删除 {path}", bool(rc))


# ---------------- 提交作业 ----------------
JOBS = {
    "wordcount": "WordCount（自带 jar）",
    "streaming": "WordCount（Python Streaming）",
    "grep": "Grep 正则统计（自带 jar）",
    "pi": "估算圆周率 Pi（自带 jar）",
}


@app.route("/submit", methods=["GET", "POST"])
def submit():
    f = request.form
    if request.method == "POST":
        kind = f.get("kind")
        src, dst = hdfs_path(f.get("input")), hdfs_path(f.get("output"))
        if kind == "pi":
            maps, samples = f.get("maps", "4"), f.get("samples", "10000")
            if not (maps.isdigit() and samples.isdigit()):
                return page("submit", form_html(f), "Map 数和样本数必须是整数", True)
            args = ["yarn", "jar", EXAMPLES_JAR, "pi", maps, samples]
        else:
            if dst in ("/", src):
                return page("submit", form_html(f), "输出目录不能是根目录或输入目录", True)
            sh(["hdfs", "dfs", "-rm", "-r", "-f", "-skipTrash", dst])  # 输出目录已存在时 MapReduce 会直接失败
            if kind == "wordcount":
                args = ["yarn", "jar", EXAMPLES_JAR, "wordcount", src, dst]
            elif kind == "grep":
                args = ["yarn", "jar", EXAMPLES_JAR, "grep", src, dst, f.get("regex") or "[a-z]+"]
            elif kind == "streaming":
                args = ["hadoop", "jar", STREAMING_JAR, "-files", "/shared/mapper.py,/shared/reducer.py",
                        "-mapper", "python3 mapper.py", "-reducer", "python3 reducer.py",
                        "-combiner", "python3 reducer.py", "-input", src, "-output", dst]
                sep = f.get("sep", "")
                if sep:
                    args[5:5] = ["-cmdenv", f"WC_SEP={sep}"]  # 须在 -files 等通用选项之后
            else:
                abort(400)
        # 后台运行，日志写到文件，页面立即返回去作业列表
        log = f"/opt/hadoop/logs/webui-job-{datetime.now():%Y%m%d-%H%M%S}.log"
        with open(log, "w") as fh:
            subprocess.Popen(args, stdout=fh, stderr=subprocess.STDOUT, start_new_session=True)
        return redirect(url_for("jobs", msg=f"已提交 {JOBS[kind]}，几秒后出现在列表中；客户端日志 {log}"))
    return page("submit", form_html(f))


def form_html(f):
    return frag("""<div class="card"><h2>提交 MapReduce 作业</h2><form method="post">
<table><tr><th style="width:140px">作业类型</th><td><select name="kind" id="kind" onchange="sw()">
{% for k, v in jobs.items() %}<option value="{{ k }}" {{ 'selected' if f.get('kind') == k }}>{{ v }}</option>{% endfor %}</select></td></tr>
<tr class="io"><th>输入路径</th><td><input name="input" size="40" value="{{ f.get('input', '/input/wordcount') }}"></td></tr>
<tr class="io"><th>输出路径</th><td><input name="output" size="40" value="{{ f.get('output', '/output/webui') }}"> <span class="mute">已存在会先删除</span></td></tr>
<tr class="opt-streaming"><th>分隔符</th><td><input name="sep" size="4" value="{{ f.get('sep', '') }}"> <span class="mute">留空按空白分词；playerinfo.txt 填英文逗号</span></td></tr>
<tr class="opt-grep"><th>正则</th><td><input name="regex" value="{{ f.get('regex', '[A-Z][a-z]+') }}"></td></tr>
<tr class="opt-pi"><th>Map 数</th><td><input name="maps" size="6" value="{{ f.get('maps', '4') }}"></td></tr>
<tr class="opt-pi"><th>每 Map 样本数</th><td><input name="samples" size="10" value="{{ f.get('samples', '10000') }}"></td></tr>
</table><p><button>提交</button></p></form></div>
<script>function sw(){var k=document.getElementById('kind').value;
document.querySelectorAll('[class^=opt-]').forEach(e=>e.style.display=e.className=='opt-'+k?'':'none');
document.querySelectorAll('.io').forEach(e=>e.style.display=k=='pi'?'none':'');}sw();</script>""", jobs=JOBS, f=f)


# ---------------- 作业列表 ----------------
@app.route("/jobs")
def jobs():
    try:
        apps = (get_json(f"{RM_API}/apps").get("apps") or {}).get("app", [])
    except Exception as e:
        return page("jobs", "", f"读取 YARN 失败：{e}", True)
    apps.sort(key=lambda a: a["startedTime"], reverse=True)
    for a in apps:
        a["start"] = datetime.fromtimestamp(a["startedTime"] / 1000).strftime("%m-%d %H:%M:%S")
        a["secs"] = round(a["elapsedTime"] / 1000)
    body = frag("""<div class="card"><h2>YARN 作业（{{ apps|length }} 个） <a href="/jobs" style="font-size:13px">刷新</a></h2>
<table><tr><th>ID</th><th>名称</th><th>类型</th><th>状态</th><th>结果</th><th>进度</th><th>开始</th><th>耗时</th><th>操作</th></tr>
{% for a in apps %}<tr><td><a href="/jobs/{{ a.id }}">{{ a.id[12:] }}</a></td><td>{{ a.name }}</td><td>{{ a.applicationType }}</td>
<td>{{ a.state }}</td><td class="{{ 'ok' if a.finalStatus == 'SUCCEEDED' else ('bad' if a.finalStatus in ('FAILED','KILLED') else '') }}">{{ a.finalStatus }}</td>
<td>{{ a.progress|round|int }}%</td><td>{{ a.start }}</td><td>{{ a.secs }}s</td>
<td>{% if a.state in ('RUNNING','ACCEPTED','SUBMITTED','NEW') %}<form method="post" action="/jobs/{{ a.id }}/kill" class="inline"
onsubmit="return confirm('终止 {{ a.id }}？')"><button class="danger">终止</button></form>{% endif %}</td></tr>
{% else %}<tr><td colspan="9" class="mute">还没有作业</td></tr>{% endfor %}</table></div>""", apps=apps)
    return page("jobs", body)


@app.route("/jobs/<app_id>")
def job_detail(app_id):
    if not APP_ID.match(app_id):
        abort(404)
    a = get_json(f"{RM_API}/apps/{app_id}")["app"]
    _, logs, _ = sh(["yarn", "logs", "-applicationId", app_id, "-size", "-4096"], timeout=60)
    body = frag("""<div class="card"><h2>{{ a.id }}</h2><table>
{% for k in ['name','user','queue','applicationType','state','finalStatus','allocatedMB','allocatedVCores','diagnostics','trackingUrl'] %}
<tr><th style="width:160px">{{ k }}</th><td>{% if k == 'trackingUrl' and a[k] %}<a href="{{ a[k] }}" target="_blank">{{ a[k] }}</a>{% else %}{{ a[k] }}{% endif %}</td></tr>{% endfor %}
</table></div><div class="card"><h2>聚合日志（每个文件末尾 4 KB）</h2><pre>{{ logs or '作业未结束或日志尚未聚合' }}</pre></div>""", a=a, logs=logs)
    return page("jobs", body)


@app.post("/jobs/<app_id>/kill")
def job_kill(app_id):
    if not APP_ID.match(app_id):
        abort(404)
    rc, out, e = sh(["yarn", "application", "-kill", app_id])
    return redirect(url_for("jobs", msg=(e or out).strip().splitlines()[-1] if rc else f"已终止 {app_id}", err="1" if rc else None))


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=8090)
