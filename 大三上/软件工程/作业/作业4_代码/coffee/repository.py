"""数据访问层：DrinkRepository、OrderRepository，用 SQLite 持久化。"""
import json
import sqlite3
import threading
from dataclasses import asdict

from .models import Drink, DrinkSpec, Order, OrderStatus

SEED_DRINKS = [
    Drink(1, "美式咖啡", "经典咖啡", 1500, "浓缩咖啡 + 热水"),
    Drink(2, "拿铁", "经典咖啡", 1800, "浓缩咖啡 + 牛奶"),
    Drink(3, "卡布奇诺", "经典咖啡", 1800, "浓缩咖啡 + 奶泡"),
    Drink(4, "摩卡", "风味咖啡", 2000, "浓缩咖啡 + 巧克力 + 牛奶"),
    Drink(5, "焦糖玛奇朵", "风味咖啡", 2200, "香草糖浆 + 牛奶 + 焦糖"),
    Drink(6, "抹茶拿铁", "非咖啡", 1900, "抹茶 + 牛奶"),
]


class Database:
    def __init__(self, path=":memory:"):
        self.conn = sqlite3.connect(path, check_same_thread=False)
        self.conn.row_factory = sqlite3.Row
        self.lock = threading.RLock()   # 支付通知、咖啡机上报来自不同线程
        with self.lock:
            self.conn.executescript("""
            CREATE TABLE IF NOT EXISTS drink(
                drink_id INTEGER PRIMARY KEY, name TEXT, category TEXT,
                base_price INTEGER, descr TEXT);
            CREATE TABLE IF NOT EXISTS orders(
                order_no TEXT PRIMARY KEY, user_id TEXT, drink_id INTEGER, drink_name TEXT,
                spec TEXT, amount INTEGER, machine_id TEXT, status TEXT, pickup_code TEXT,
                transaction_id TEXT, created_at REAL, paid_at REAL);
            """)
            if not self.conn.execute("SELECT 1 FROM drink").fetchone():
                self.conn.executemany("INSERT INTO drink VALUES(?,?,?,?,?)",
                                      [(d.drink_id, d.name, d.category, d.base_price, d.desc)
                                       for d in SEED_DRINKS])
            self.conn.commit()


class DrinkRepository:
    def __init__(self, db: Database):
        self.db = db

    def find_by_id(self, drink_id: int) -> Drink | None:
        with self.db.lock:
            r = self.db.conn.execute("SELECT * FROM drink WHERE drink_id=?", (drink_id,)).fetchone()
        return Drink(r["drink_id"], r["name"], r["category"], r["base_price"], r["descr"]) if r else None

    def find_all(self) -> list[Drink]:
        with self.db.lock:
            rows = self.db.conn.execute("SELECT * FROM drink ORDER BY drink_id").fetchall()
        return [Drink(r["drink_id"], r["name"], r["category"], r["base_price"], r["descr"]) for r in rows]


class OrderRepository:
    def __init__(self, db: Database):
        self.db = db

    def save(self, o: Order):
        with self.db.lock:
            self.db.conn.execute(
                "INSERT INTO orders VALUES(?,?,?,?,?,?,?,?,?,?,?,?)",
                (o.order_no, o.user_id, o.drink_id, o.drink_name, json.dumps(asdict(o.spec), ensure_ascii=False),
                 o.amount, o.machine_id, o.status.value, o.pickup_code, o.transaction_id, o.created_at, o.paid_at))
            self.db.conn.commit()

    def update(self, o: Order):
        with self.db.lock:
            self.db.conn.execute(
                "UPDATE orders SET status=?, pickup_code=?, transaction_id=?, paid_at=? WHERE order_no=?",
                (o.status.value, o.pickup_code, o.transaction_id, o.paid_at, o.order_no))
            self.db.conn.commit()

    def find_by_order_no(self, order_no: str) -> Order | None:
        with self.db.lock:
            r = self.db.conn.execute("SELECT * FROM orders WHERE order_no=?", (order_no,)).fetchone()
        if not r:
            return None
        return Order(r["order_no"], r["user_id"], r["drink_id"], r["drink_name"],
                     DrinkSpec(**json.loads(r["spec"])), r["amount"], r["machine_id"],
                     OrderStatus(r["status"]), r["pickup_code"], r["transaction_id"],
                     r["created_at"], r["paid_at"])
