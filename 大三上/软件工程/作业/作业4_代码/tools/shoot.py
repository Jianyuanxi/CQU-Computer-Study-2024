"""走一遍“定制与下单”流程并截取各页面（需先运行 app.py）。输出到 ../作业4_截图/"""
import os
import sys

from playwright.sync_api import sync_playwright

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "作业4_截图")
os.makedirs(OUT, exist_ok=True)
URL = "http://127.0.0.1:5000"


def shot(page, name):
    page.locator(".phone").screenshot(path=os.path.join(OUT, name))
    print("saved", name)


with sync_playwright() as p:
    b = p.chromium.launch(channel="chrome")
    page = b.new_page(viewport={"width": 430, "height": 780}, device_scale_factor=2)
    page.goto(URL)
    page.wait_for_selector(".item")
    shot(page, "1_饮品菜单页.png")
    page.locator(".item", has_text="拿铁").locator(".plus").click()
    page.click("[data-k=size] >> text=大杯")
    page.click("[data-k=temperature] >> text=冰")
    page.click("[data-k=sweetness] >> text=半糖")
    page.click(".qty button >> nth=1")
    shot(page, "2_饮品定制页.png")
    page.click("text=提交订单")
    page.wait_for_selector("#pay.on")
    page.wait_for_function("document.getElementById('pQr').complete && document.getElementById('pQr').naturalWidth > 0")
    page.wait_for_timeout(1200)
    shot(page, "3_订单支付页.png")
    page.click("text=模拟微信扫码付款")
    page.wait_for_selector("#s2.on")
    page.wait_for_timeout(300)
    shot(page, "4_制作中.png")
    page.wait_for_selector("#s3.on", timeout=15000)
    page.wait_for_timeout(300)
    shot(page, "5_制作完成.png")
    order_no = page.evaluate("order.order_no")
    print("order", order_no)
    log = page.evaluate("fetch('/sim-device/log').then(r=>r.json())")
    print("device log", log)
    b.close()
