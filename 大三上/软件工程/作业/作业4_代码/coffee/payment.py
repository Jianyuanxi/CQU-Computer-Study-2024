"""第三方支付：PaymentService（业务层）+ WxPayGateway（适配器）+ MockWxPayPlatform（微信支付平台的仿真桩）。

仿真方式参照微信支付 APIv3 的 Native 支付流程：
  1. 商户调用统一下单接口（unifiedOrder），平台返回 code_url，页面把它生成二维码；
  2. 顾客扫码付款后，平台向商户的通知地址发送支付结果通知：
     报文主体 resource 用 AEAD_AES_256_GCM 加密，请求头带签名；
  3. 商户先验签（verifySign），再用 APIv3 密钥解密（decrypt），得到订单号与交易号。
真实平台用 RSA 证书签名，这里用 HMAC-SHA256 代替，加解密算法与真实接口一致。
"""
import base64
import hashlib
import hmac
import json
import os
import time
import uuid

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

from .models import PayInfo

MCH_ID = "1900000109"                         # 仿真商户号
API_V3_KEY = b"sim-apiv3-key-32bytes-0123456789"  # 32 字节，AES-256 密钥
SIGN_KEY = b"sim-platform-sign-key"           # 仿真平台签名密钥


class PayError(Exception):
    pass


def _sign(timestamp: str, nonce: str, body: str) -> str:
    msg = f"{timestamp}\n{nonce}\n{body}\n".encode()
    return base64.b64encode(hmac.new(SIGN_KEY, msg, hashlib.sha256).digest()).decode()


class MockWxPayPlatform:
    """微信支付平台的桩模块：保存预支付单，模拟“顾客扫码付款”并回调商户。"""

    def __init__(self):
        self.prepay = {}          # order_no -> amount
        self.notify_handler = None  # 商户通知地址（这里直接是回调函数）

    def native_order(self, order_no: str, amount: int, description: str) -> str:
        if amount <= 0:
            raise PayError("金额必须大于 0")
        self.prepay[order_no] = amount
        return f"weixin://wxpay/bizpayurl?pr=SIM{order_no}"

    def simulate_scan_pay(self, order_no: str, repeat: int = 1):
        """模拟顾客扫码付款成功。repeat>1 时模拟平台重复通知。"""
        if order_no not in self.prepay:
            raise PayError("预支付单不存在")
        resource = {"out_trade_no": order_no, "transaction_id": "4200" + uuid.uuid4().hex[:24],
                    "trade_state": "SUCCESS", "amount": {"total": self.prepay[order_no]}, "mchid": MCH_ID}
        nonce = uuid.uuid4().hex[:16]
        ciphertext = AESGCM(API_V3_KEY).encrypt(nonce.encode()[:12], json.dumps(resource).encode(),
                                                b"transaction")
        body = json.dumps({"id": uuid.uuid4().hex, "event_type": "TRANSACTION.SUCCESS",
                           "resource": {"algorithm": "AEAD_AES_256_GCM", "associated_data": "transaction",
                                        "nonce": nonce[:12],
                                        "ciphertext": base64.b64encode(ciphertext).decode()}})
        ts = str(int(time.time()))
        headers = {"Wechatpay-Timestamp": ts, "Wechatpay-Nonce": nonce,
                   "Wechatpay-Signature": _sign(ts, nonce, body)}
        results = [self.notify_handler(headers, body) for _ in range(repeat)]
        return results[-1]


class WxPayGateway:
    """适配器：封装微信支付接口。更换支付渠道时只替换本类。"""

    def __init__(self, platform: MockWxPayPlatform):
        self.platform = platform

    def unified_order(self, order_no: str, amount: int, description: str) -> str:
        return self.platform.native_order(order_no, amount, description)

    @staticmethod
    def verify_sign(headers: dict, body: str) -> bool:
        expected = _sign(headers.get("Wechatpay-Timestamp", ""), headers.get("Wechatpay-Nonce", ""), body)
        return hmac.compare_digest(expected, headers.get("Wechatpay-Signature", ""))

    @staticmethod
    def decrypt(resource: dict) -> dict:
        plain = AESGCM(API_V3_KEY).decrypt(resource["nonce"].encode(),
                                           base64.b64decode(resource["ciphertext"]),
                                           resource["associated_data"].encode())
        return json.loads(plain)


class PaymentService:
    """业务层：发起支付、处理支付结果并转交 OrderService。"""

    PAY_TIMEOUT = 15 * 60  # 支付有效期 15 分钟

    def __init__(self, gateway: WxPayGateway):
        self.gateway = gateway
        self.order_service = None   # 由装配代码注入，避免循环依赖

    def create_payment(self, order) -> PayInfo:
        code_url = self.gateway.unified_order(order.order_no, order.amount, f"自助咖啡-{order.drink_name}")
        return PayInfo(order.order_no, code_url, order.amount, order.created_at + self.PAY_TIMEOUT)

    def on_pay_notify(self, headers: dict, body: str) -> dict:
        """支付结果通知入口（WxPayGateway 验签解密后调用 on_pay_success）。"""
        if not self.gateway.verify_sign(headers, body):
            return {"code": "FAIL", "message": "签名错误"}
        data = self.gateway.decrypt(json.loads(body)["resource"])
        if data.get("trade_state") != "SUCCESS":
            return {"code": "SUCCESS", "message": "非成功状态，忽略"}
        return self.on_pay_success(data["out_trade_no"], data["transaction_id"], data["amount"]["total"])

    def on_pay_success(self, order_no: str, transaction_id: str, paid_amount: int) -> dict:
        self.order_service.on_paid(order_no, transaction_id, paid_amount)
        return {"code": "SUCCESS", "message": "成功"}
