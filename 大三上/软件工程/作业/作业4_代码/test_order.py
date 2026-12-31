"""“定制与下单”用例的单元测试。运行：python -m unittest -v test_order"""
import json
import time
import unittest

from coffee import build_system
from coffee.models import CreateOrderReq, DrinkSpec, IllegalStateError, OrderStatus
from coffee.service import BizError


def wait_status(svc, order_no, status, timeout=3.0):
    end = time.time() + timeout
    while time.time() < end:
        o = svc.order_repo.find_by_order_no(order_no)
        if o.status == status:
            return o
        time.sleep(0.02)
    return svc.order_repo.find_by_order_no(order_no)


class OrderUseCaseTest(unittest.TestCase):
    def setUp(self):
        self.sys = build_system(make_seconds=0.2, pay_timeout=0.5)
        self.svc = self.sys["order_service"]
        self.pushed = []

    def create(self, **spec):
        vo = self.svc.create_order("u1001", CreateOrderReq(2, DrinkSpec(**spec)))   # 2 号：拿铁 18 元
        self.sys["push"].subscribe(vo.order_no, lambda m: self.pushed.append(m["status"]))
        return vo

    def test_01_server_side_amount(self):
        """服务端计价：拿铁大杯 (18+3)×2 = 42 元"""
        vo = self.create(size="大杯", quantity=2)
        self.assertEqual(vo.amount, 4200)
        self.assertEqual(vo.status, "UNPAID")
        self.assertTrue(vo.code_url.startswith("weixin://wxpay/bizpayurl"))

    def test_02_invalid_spec_rejected(self):
        with self.assertRaises(ValueError):
            self.create(quantity=6)
        with self.assertRaises(ValueError):
            self.create(size="超大杯")
        with self.assertRaises(BizError):
            self.svc.create_order("u1001", CreateOrderReq(99, DrinkSpec()))

    def test_03_full_flow(self):
        """扫码付款 → PAID → MAKING → COMPLETED，并按顺序推送给页面"""
        vo = self.create()
        res = self.sys["platform"].simulate_scan_pay(vo.order_no)
        self.assertEqual(res["code"], "SUCCESS")
        o = wait_status(self.svc, vo.order_no, OrderStatus.COMPLETED)
        self.assertEqual(o.status, OrderStatus.COMPLETED)
        self.assertEqual(len(o.pickup_code), 4)
        self.assertEqual(self.pushed, ["PAID", "MAKING", "COMPLETED"])
        self.assertIn(vo.order_no, " ".join(self.sys["machines"]["M001"].log))

    def test_04_duplicate_notify_idempotent(self):
        """平台重复通知 3 次，订单只处理一次，咖啡机只收到一条指令"""
        vo = self.create()
        self.sys["platform"].simulate_scan_pay(vo.order_no, repeat=3)
        wait_status(self.svc, vo.order_no, OrderStatus.COMPLETED)
        log = self.sys["machines"]["M001"].log
        self.assertEqual(sum("收到制作指令" in x for x in log), 1)
        self.assertEqual(self.pushed.count("PAID"), 1)

    def test_05_bad_signature_rejected(self):
        vo = self.create()
        platform = self.sys["platform"]
        captured = {}
        real = platform.notify_handler
        platform.notify_handler = lambda h, b: captured.update(h=h, b=b)
        platform.simulate_scan_pay(vo.order_no)
        platform.notify_handler = real
        forged = json.loads(captured["b"])
        forged["id"] = "tampered"
        res = self.sys["payment"].on_pay_notify(captured["h"], json.dumps(forged))
        self.assertEqual(res["code"], "FAIL")
        self.assertEqual(self.svc.order_repo.find_by_order_no(vo.order_no).status, OrderStatus.UNPAID)

    def test_06_timeout_cancel(self):
        """超时未支付自动取消，之后再收到支付通知也不会制作"""
        vo = self.create()
        o = wait_status(self.svc, vo.order_no, OrderStatus.CANCELLED)
        self.assertEqual(o.status, OrderStatus.CANCELLED)
        self.sys["platform"].simulate_scan_pay(vo.order_no)
        self.assertEqual(self.svc.order_repo.find_by_order_no(vo.order_no).status, OrderStatus.CANCELLED)

    def test_07_illegal_transition(self):
        vo = self.create()
        o = self.svc.order_repo.find_by_order_no(vo.order_no)
        with self.assertRaises(IllegalStateError):
            o.mark_completed()           # 未支付不能直接完成

    def test_08_user_cancel_and_ownership(self):
        vo = self.create()
        with self.assertRaises(BizError):
            self.svc.cancel_by_user("u2002", vo.order_no)   # 不能取消别人的订单
        self.svc.cancel_by_user("u1001", vo.order_no)
        self.assertEqual(self.svc.order_repo.find_by_order_no(vo.order_no).status, OrderStatus.CANCELLED)


if __name__ == "__main__":
    unittest.main(verbosity=2)
