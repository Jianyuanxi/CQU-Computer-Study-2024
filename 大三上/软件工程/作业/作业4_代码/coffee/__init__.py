"""自助咖啡机系统：“定制与下单”用例实现。"""
from .device import DeviceService, MachineClient, MockMqttBroker
from .payment import MockWxPayPlatform, PaymentService, WxPayGateway
from .repository import Database, DrinkRepository, OrderRepository
from .service import OrderService, PushHub


def build_system(db_path=":memory:", make_seconds=6.0, pay_timeout=None, machines=("M001",)):
    """装配各层对象（依赖注入），返回一个字典，供控制器和测试使用。"""
    db = Database(db_path)
    platform = MockWxPayPlatform()
    payment = PaymentService(WxPayGateway(platform))
    broker = MockMqttBroker()
    device = DeviceService(broker)
    push = PushHub()
    order_service = OrderService(DrinkRepository(db), OrderRepository(db), payment, device, push, pay_timeout)
    payment.order_service = order_service
    device.order_service = order_service
    platform.notify_handler = payment.on_pay_notify     # 平台的“通知地址”
    clients = {m: MachineClient(m, broker, device, make_seconds) for m in machines}
    return {"order_service": order_service, "payment": payment, "platform": platform,
            "device": device, "push": push, "machines": clients, "drink_repo": order_service.drink_repo}
