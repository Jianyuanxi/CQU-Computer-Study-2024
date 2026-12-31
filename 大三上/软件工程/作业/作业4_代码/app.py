"""表示层入口：OrderController（Flask 接口）+ 静态页面 OrderPage。
运行：python app.py，浏览器打开 http://127.0.0.1:5000
"""
import io
import json
import queue
from dataclasses import asdict

import qrcode
from flask import Flask, Response, jsonify, request, send_from_directory

from coffee import build_system
from coffee.models import CreateOrderReq, DrinkSpec
from coffee.service import BizError

app = Flask(__name__, static_folder="static")
SYS = build_system(db_path="coffee.db", make_seconds=6.0)
TOKENS = {"demo-token": "u1001"}   # 仿真登录态：token -> 用户编号


def current_user():
    user = TOKENS.get(request.headers.get("Authorization", "").removeprefix("Bearer "))
    if user is None:
        raise PermissionError
    return user


@app.errorhandler(PermissionError)
def _no_login(_):
    return jsonify(code=401, msg="请先登录"), 401


@app.errorhandler(BizError)
@app.errorhandler(ValueError)
def _biz_error(e):
    return jsonify(code=400, msg=str(e)), 400


class OrderController:
    """只做参数绑定和登录校验，业务全部交给 OrderService。"""

    @staticmethod
    @app.get("/api/drinks")
    def list_drinks():
        return jsonify(code=0, data=[asdict(d) for d in SYS["drink_repo"].find_all()])

    @staticmethod
    @app.post("/api/orders")
    def create_order():
        user = current_user()
        body = request.get_json(force=True)
        spec = body.get("spec", {})
        req = CreateOrderReq(int(body["drinkId"]),
                             DrinkSpec(spec.get("size"), spec.get("temperature"), spec.get("sweetness"),
                                       int(spec.get("quantity", 0))),
                             body.get("machineId", "M001"))
        vo = SYS["order_service"].create_order(user, req)
        return jsonify(code=0, data=asdict(vo))

    @staticmethod
    @app.get("/api/orders/<order_no>")
    def query_order(order_no):
        from coffee.models import OrderVO
        order = SYS["order_service"].get_own(current_user(), order_no)
        return jsonify(code=0, data=asdict(OrderVO.of(order)))

    @staticmethod
    @app.post("/api/orders/<order_no>/cancel")
    def cancel_order(order_no):
        SYS["order_service"].cancel_by_user(current_user(), order_no)
        return jsonify(code=0)

    @staticmethod
    @app.get("/api/orders/<order_no>/events")
    def order_events(order_no):
        """服务端推送订单状态（SSE）。EventSource 不能带请求头，token 走查询参数。"""
        if TOKENS.get(request.args.get("token")) is None:
            raise PermissionError
        q = queue.Queue()
        SYS["push"].subscribe(order_no, q.put)

        def stream():
            try:
                yield ": connected\n\n"
                while True:
                    try:
                        msg = q.get(timeout=15)
                        yield f"data: {json.dumps(msg, ensure_ascii=False)}\n\n"
                        if msg["status"] in ("COMPLETED", "CANCELLED"):
                            return
                    except queue.Empty:
                        yield ": ping\n\n"
            finally:
                SYS["push"].unsubscribe(order_no, q.put)
        return Response(stream(), mimetype="text/event-stream")

    @staticmethod
    @app.get("/api/qrcode")
    def qr():
        buf = io.BytesIO()
        qrcode.make(request.args.get("text", ""), box_size=6, border=2).save(buf, "PNG")
        return Response(buf.getvalue(), mimetype="image/png")


# ---------- 仿真微信支付平台：模拟顾客用微信扫码付款 ----------
@app.post("/sim-wxpay/scan/<order_no>")
def sim_scan_pay(order_no):
    return jsonify(SYS["platform"].simulate_scan_pay(order_no))


@app.get("/sim-device/log")
def device_log():
    return jsonify({m: c.log for m, c in SYS["machines"].items()})


@app.get("/")
def index():
    return send_from_directory("static", "index.html")


if __name__ == "__main__":
    app.run(host="127.0.0.1", port=5000, threaded=True)
