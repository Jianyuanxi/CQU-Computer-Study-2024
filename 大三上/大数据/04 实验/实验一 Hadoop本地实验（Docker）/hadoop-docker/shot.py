"""用本机 Edge（Playwright 无头）截取各 Web UI，存到 ../截图/。用法：python shot.py"""
import json
import pathlib
import urllib.request

from playwright.sync_api import sync_playwright

OUT = pathlib.Path(__file__).resolve().parent.parent / "截图"
OUT.mkdir(exist_ok=True)

jobs = json.load(urllib.request.urlopen("http://localhost:19888/ws/v1/history/mapreduce/jobs"))["jobs"]["job"]
ecom1 = max((j for j in jobs if j["name"] == "ecom-1-clean-join"), key=lambda j: j["startTime"])["id"]
combiner = max((j for j in jobs if j["name"] == "corpus-with-combiner"), key=lambda j: j["startTime"])["id"]

PAGES = [
    ("01-HDFS概览", "http://localhost:9870/dfshealth.html#tab-overview"),
    ("02-HDFS-DataNode", "http://localhost:9870/dfshealth.html#tab-datanode"),
    ("03-HDFS文件浏览", "http://localhost:9870/explorer.html#/output"),
    ("04-YARN作业列表", "http://localhost:8088/cluster/apps"),
    ("05-YARN节点", "http://localhost:8088/cluster/nodes"),
    ("06-JobHistory作业列表", "http://localhost:19888/jobhistory"),
    ("07-JobHistory-Combiner作业计数器", f"http://localhost:19888/jobhistory/jobcounters/{combiner}"),
    ("12-进阶案例-作业1计数器", f"http://localhost:19888/jobhistory/jobcounters/{ecom1}"),
    ("13-进阶案例-HDFS输出目录", "http://localhost:9870/explorer.html#/output/ecom"),
    ("08-管理台概览", "http://localhost:8090/"),
    ("09-管理台HDFS浏览", "http://localhost:8090/hdfs?path=/output/player-streaming"),
    ("10-管理台提交作业", "http://localhost:8090/submit"),
    ("11-管理台作业列表", "http://localhost:8090/jobs"),
]

with sync_playwright() as p:
    browser = p.chromium.launch(channel="msedge")
    page = browser.new_page(viewport={"width": 1400, "height": 900}, locale="zh-CN")
    for name, url in PAGES:
        page.goto(url, wait_until="networkidle")
        page.wait_for_timeout(1500)  # HDFS 页面的表格由 JS 异步填充
        page.screenshot(path=str(OUT / f"{name}.png"), full_page=True)
        print(name, url)
    browser.close()
