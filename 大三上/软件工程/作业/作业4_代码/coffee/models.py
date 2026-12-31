"""实体类与数据对象（对应作业3表1中的 Order 及 CreateOrderReq、DrinkSpec、OrderVO、PayInfo、MakeCmd）。
金额一律以“分”为单位的整数保存，避免浮点误差。
"""
import random
import time
from dataclasses import dataclass, field, asdict
from enum import Enum


class OrderStatus(str, Enum):
    UNPAID = "UNPAID"        # 待支付
    PAID = "PAID"            # 已支付
    MAKING = "MAKING"        # 制作中
    COMPLETED = "COMPLETED"  # 已完成
    CANCELLED = "CANCELLED"  # 已取消


class IllegalStateError(Exception):
    """订单状态不允许当前操作。"""


@dataclass
class Drink:
    drink_id: int
    name: str
    category: str
    base_price: int          # 中杯基础价，单位：分
    desc: str = ""


@dataclass
class DrinkSpec:
    """饮品规格：杯型、温度、甜度、数量。"""
    size: str = "中杯"        # 中杯 / 大杯
    temperature: str = "热"   # 热 / 冰
    sweetness: str = "标准糖"  # 无糖 / 半糖 / 标准糖
    quantity: int = 1         # 1～5

    SIZES = ("中杯", "大杯")
    TEMPERATURES = ("热", "冰")
    SWEETNESS = ("无糖", "半糖", "标准糖")

    def validate(self):
        """服务端再次校验（页面的 validateSpec() 只是前置校验，不能信任）。"""
        if self.size not in self.SIZES:
            raise ValueError(f"杯型不合法：{self.size}")
        if self.temperature not in self.TEMPERATURES:
            raise ValueError(f"温度不合法：{self.temperature}")
        if self.sweetness not in self.SWEETNESS:
            raise ValueError(f"甜度不合法：{self.sweetness}")
        if not isinstance(self.quantity, int) or not 1 <= self.quantity <= 5:
            raise ValueError("数量须为 1～5 杯")


@dataclass
class CreateOrderReq:
    """下单请求。注意：不含价格字段，金额只在服务端计算。"""
    drink_id: int
    spec: DrinkSpec
    machine_id: str = "M001"


@dataclass
class PayInfo:
    order_no: str
    code_url: str
    amount: int
    expire_at: float


@dataclass
class MakeCmd:
    """下发给咖啡机的制作指令。"""
    order_no: str
    machine_id: str
    drink_name: str
    spec: DrinkSpec


@dataclass
class Order:
    order_no: str
    user_id: str
    drink_id: int
    drink_name: str
    spec: DrinkSpec
    amount: int
    machine_id: str
    status: OrderStatus = OrderStatus.UNPAID
    pickup_code: str = ""
    transaction_id: str = ""
    created_at: float = field(default_factory=time.time)
    paid_at: float = 0.0

    @staticmethod
    def gen_order_no() -> str:
        """订单号：时间戳 + 4 位随机数，如 202612041530120387。"""
        return time.strftime("%Y%m%d%H%M%S") + f"{random.randint(0, 9999):04d}"

    # ---- 状态流转只能经由以下方法，保证 UNPAID→PAID→MAKING→COMPLETED ----
    def _require(self, *allowed: OrderStatus):
        if self.status not in allowed:
            raise IllegalStateError(f"订单 {self.order_no} 当前为 {self.status.value}，不允许此操作")

    def mark_paid(self, transaction_id: str):
        self._require(OrderStatus.UNPAID)
        self.status = OrderStatus.PAID
        self.transaction_id = transaction_id
        self.paid_at = time.time()
        self.pickup_code = f"{random.randint(0, 9999):04d}"

    def mark_making(self):
        self._require(OrderStatus.PAID)
        self.status = OrderStatus.MAKING

    def mark_completed(self):
        self._require(OrderStatus.MAKING)
        self.status = OrderStatus.COMPLETED

    def cancel(self):
        self._require(OrderStatus.UNPAID)
        self.status = OrderStatus.CANCELLED


@dataclass
class OrderVO:
    """返回给页面的订单信息。"""
    order_no: str
    drink_name: str
    spec: dict
    amount: int
    status: str
    pickup_code: str
    machine_id: str
    code_url: str = ""
    expire_at: float = 0.0

    @staticmethod
    def of(order: Order, pay: PayInfo | None = None) -> "OrderVO":
        return OrderVO(order.order_no, order.drink_name, asdict(order.spec), order.amount,
                       order.status.value, order.pickup_code, order.machine_id,
                       pay.code_url if pay else "", pay.expire_at if pay else 0.0)
