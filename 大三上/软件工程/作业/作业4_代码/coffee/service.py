"""业务逻辑层：OrderService 编排下单、计价、支付结果处理、制作结果处理、超时取消。"""
import threading
from dataclasses import asdict

from .device import DeviceService
from .models import (CreateOrderReq, IllegalStateError, MakeCmd, Order, OrderStatus, OrderVO)
from .payment import PaymentService
from .repository import DrinkRepository, OrderRepository

SIZE_EXTRA = {"中杯": 0, "大杯": 300}   # 大杯加 3 元


class BizError(Exception):
    pass


class PushHub:
    """服务端推送通道：OrderService 把订单状态推给订阅了该订单的页面（设计中为 WebSocket，实现用 SSE）。"""

    def __init__(self):
        self.listeners = {}
        self.lock = threading.Lock()

    def subscribe(self, order_no, callback):
        with self.lock:
            self.listeners.setdefault(order_no, []).append(callback)

    def unsubscribe(self, order_no, callback):
        with self.lock:
            if callback in self.listeners.get(order_no, []):
                self.listeners[order_no].remove(callback)

    def push(self, order_no, message: dict):
        with self.lock:
            cbs = list(self.listeners.get(order_no, []))
        for cb in cbs:
            cb(message)


class OrderService:
    def __init__(self, drink_repo: DrinkRepository, order_repo: OrderRepository,
                 payment: PaymentService, device: DeviceService, push: PushHub,
                 pay_timeout: float | None = None):
        self.drink_repo, self.order_repo = drink_repo, order_repo
        self.payment, self.device, self.push_hub = payment, device, push
        self.pay_timeout = pay_timeout if pay_timeout is not None else PaymentService.PAY_TIMEOUT
        self.lock = threading.RLock()   # 同一时刻只处理一个状态变更，保证幂等
        self.timers = {}

    # ---------- 图1：下单与发起支付 ----------
    def create_order(self, user_id: str, req: CreateOrderReq) -> OrderVO:
        req.spec.validate()
        drink = self.drink_repo.find_by_id(req.drink_id)
        if drink is None:
            raise BizError("饮品不存在")
        amount = self.calc_amount(drink.base_price, req.spec)
        order = Order(Order.gen_order_no(), user_id, drink.drink_id, drink.name, req.spec, amount, req.machine_id)
        self.order_repo.save(order)
        self._schedule_timeout(order.order_no)
        pay = self.payment.create_payment(order)
        return OrderVO.of(order, pay)

    @staticmethod
    def calc_amount(base_price: int, spec) -> int:
        """服务端计价：(基础价 + 杯型加价) × 数量，单位：分。"""
        return (base_price + SIZE_EXTRA[spec.size]) * spec.quantity

    def _schedule_timeout(self, order_no):
        t = threading.Timer(self.pay_timeout, self.cancel_if_unpaid, args=(order_no,))
        t.daemon = True
        self.timers[order_no] = t
        t.start()

    # ---------- 图2：支付确认与制作 ----------
    def on_paid(self, order_no: str, transaction_id: str, paid_amount: int):
        with self.lock:
            order = self.order_repo.find_by_order_no(order_no)
            if order is None:
                raise BizError("订单不存在")
            if order.status != OrderStatus.UNPAID:
                return                     # 重复通知：已处理过，直接返回（幂等）
            if paid_amount != order.amount:
                raise BizError(f"支付金额 {paid_amount} 与订单金额 {order.amount} 不符")
            order.mark_paid(transaction_id)
            self.order_repo.update(order)
            timer = self.timers.pop(order_no, None)
            if timer:
                timer.cancel()
            self._push(order)
            cmd = MakeCmd(order.order_no, order.machine_id, order.drink_name, order.spec)
            if self.device.dispatch_make(cmd):
                order.mark_making()
                self.order_repo.update(order)
                self._push(order)

    def on_make_done(self, order_no: str):
        with self.lock:
            order = self.order_repo.find_by_order_no(order_no)
            if order and order.status == OrderStatus.MAKING:
                order.mark_completed()
                self.order_repo.update(order)
                self._push(order)

    # ---------- 取消 ----------
    def cancel_if_unpaid(self, order_no: str):
        with self.lock:
            order = self.order_repo.find_by_order_no(order_no)
            if order and order.status == OrderStatus.UNPAID:
                order.cancel()
                self.order_repo.update(order)
                self._push(order)

    def cancel_by_user(self, user_id: str, order_no: str):
        with self.lock:
            order = self.get_own(user_id, order_no)
            try:
                order.cancel()
            except IllegalStateError:
                raise BizError("订单已支付，不能取消")
            self.order_repo.update(order)
            timer = self.timers.pop(order_no, None)
            if timer:
                timer.cancel()
            self._push(order)

    def get_own(self, user_id: str, order_no: str) -> Order:
        order = self.order_repo.find_by_order_no(order_no)
        if order is None or order.user_id != user_id:
            raise BizError("订单不存在")
        return order

    def _push(self, order: Order):
        self.push_hub.push(order.order_no, asdict(OrderVO.of(order)))
