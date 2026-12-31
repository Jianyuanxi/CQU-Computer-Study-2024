"""咖啡机硬件：DeviceService（业务层）+ MachineClient（咖啡机终端的桩模块）+ MockMqttBroker（MQTT 的进程内仿真）。

设计中云端通过 MQTT 向咖啡机下发制作指令。这里用进程内的发布/订阅代替 MQTT：
DeviceService 向主题 coffee/<machine_id>/cmd 发布 MakeCmd，MachineClient 订阅该主题，
收到后先回执（ack），再“制作”若干秒，完成后调用 report_done() 上报。
"""
import queue
import threading
import time

from .models import MakeCmd


class DeviceError(Exception):
    pass


class MockMqttBroker:
    def __init__(self):
        self.subscribers = {}

    def subscribe(self, topic: str, callback):
        self.subscribers[topic] = callback

    def publish(self, topic: str, payload):
        cb = self.subscribers.get(topic)
        if cb is None:
            raise DeviceError(f"咖啡机离线：{topic} 无订阅者")
        return cb(payload)


class MachineClient:
    """咖啡机终端桩：接收指令、返回执行状态、制作完成后上报。"""

    def __init__(self, machine_id: str, broker: MockMqttBroker, device_service: "DeviceService",
                 make_seconds: float = 6.0):
        self.machine_id = machine_id
        self.device_service = device_service
        self.make_seconds = make_seconds
        self.tasks = queue.Queue()
        self.log = []
        broker.subscribe(f"coffee/{machine_id}/cmd", self.on_command)
        threading.Thread(target=self._worker, daemon=True).start()

    def on_command(self, cmd: MakeCmd) -> dict:
        self.tasks.put(cmd)
        self.log.append(f"收到制作指令 {cmd.order_no}：{cmd.drink_name} {cmd.spec.size}"
                        f"/{cmd.spec.temperature}/{cmd.spec.sweetness} ×{cmd.spec.quantity}")
        return {"ack": True, "machine_id": self.machine_id, "state": "ACCEPTED"}

    def _worker(self):
        while True:
            cmd = self.tasks.get()
            time.sleep(self.make_seconds)        # 模拟磨豆、萃取、出杯
            self.report_done(cmd.order_no)

    def report_done(self, order_no: str):
        self.log.append(f"制作完成 {order_no}")
        self.device_service.on_machine_report(order_no, "DONE")


class DeviceService:
    def __init__(self, broker: MockMqttBroker):
        self.broker = broker
        self.order_service = None   # 由装配代码注入

    def dispatch_make(self, cmd: MakeCmd) -> bool:
        reply = self.broker.publish(f"coffee/{cmd.machine_id}/cmd", cmd)
        return bool(reply and reply.get("ack"))

    def on_machine_report(self, order_no: str, result: str):
        if result == "DONE":
            self.order_service.on_make_done(order_no)
